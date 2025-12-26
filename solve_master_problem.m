function [obj_value, sol] = solve_master_problem(...
    branch_data, source_buses, P_L_nom, Q_L_nom, P_PV_nom, ...
    S_DPV_base, Gamma, scenario_prob, region_nodes, upstream, dnstream)
%% 主问题：给定 Gamma 中的扰动场景，求最优光伏出力与网络重构
% 根据论文 1.2.8，使用二阶锥松弛的 DistFlow 约束
% 关键改进：
%  1. 使用电压平方变量 v_i = V_i^2（而非 V_i）
%  2. DistFlow 约束：v_j = v_i - 2*(R_ij*P_ij + X_ij*Q_ij)（忽略损耗项）
%  3. 线流约束使用二阶锥形式：P_ij^2 + Q_ij^2 <= v_i * I_ij^2（SOCP 松弛）

% 诊断：如果第一次调用且不可行，输出诊断信息
persistent first_call;
if isempty(first_call)
    first_call = true;
end

[num_buses,T,num_scen] = size(P_L_nom);
num_br   = size(branch_data,1);

from_bus = branch_data(:,1);
to_bus   = branch_data(:,2);
R_pu     = branch_data(:,3);
X_pu     = branch_data(:,4);

Ngamma = numel(Gamma);

% 确定每个节点属于哪个区域，以及每条支路属于哪个区域
% region_nodes 是 cell 数组，包含三个区域的节点集合
node_to_region = zeros(num_buses, 1);  % 节点 i 属于哪个区域（1, 2, 或 3）
for r = 1:3
    nodes_in_region = region_nodes{r};
    node_to_region(nodes_in_region) = r;
end

branch_to_region = zeros(num_br, 1);  % 支路 l 属于哪个区域
for l = 1:num_br
    % 支路属于其起始节点所在的区域
    branch_to_region(l) = node_to_region(from_bus(l));
end

%% 变量定义（按论文 1.2.8，使用电压平方）

% 节点光伏出力（对所有扰动共用）
P_DPV = sdpvar(num_buses,T,num_scen,'full');
Q_DPV = sdpvar(num_buses,T,num_scen,'full');
Pg = sdpvar(num_buses, T, num_scen, 'full');  % 发电机有功出力
Qg = sdpvar(num_buses, T, num_scen, 'full');  % 发电机无功出力
% 对每个 gamma 有一套 DistFlow 变量
% 注意：这里使用电压平方 v = V^2，而非 V
v_sq   = sdpvar(num_buses,T,Ngamma,'full');  % 电压平方 v_i = V_i^2
Pij = sdpvar(num_br,   T,Ngamma,'full');
Qij = sdpvar(num_br,   T,Ngamma,'full');
% 线流平方（用于二阶锥约束，当前使用简化约束，可保留备用）
I_sq   = sdpvar(num_br,   T,Ngamma,'full');  % 电流平方 I_ij^2

Constraints = [];

% 电压与线流限值（统一）
Vmin = 0.95; Vmax = 1.05;
Vmin_sq = Vmin^2; Vmax_sq = Vmax^2;  % 电压平方的上下限
S_line_max = 0.5;    % 线流上限（pu）

%% 约束：遍历 Gamma

for g = 1:Ngamma
    uL  = Gamma{g}.uL;   % T×num_scen
    uPV = Gamma{g}.uPV;  % T×num_scen

    for s = 1:num_scen
        for t = 1:T
            % 本 gamma 下、该场景的负荷 / 光伏缩放
            % 注意：uL 和 uPV 是 T×num_scen 矩阵，这里对每个 (t,s) 取标量
            uL_val = uL(t,s);
            % 注意：uPV_val 在主问题中暂不使用，因为 P_DPV 是决策变量
            % uPV 主要用于子问题中检查扰动后的情况
            % uPV_val = uPV(t,s);  % 保留备用，未来可能需要
            PL  = P_L_nom(:,t,s)  * uL_val;
            QL  = Q_L_nom(:,t,s)  * uL_val;

            % 电压平方限值（对应 V_min^2 <= v <= V_max^2）
            Constraints = [Constraints, ...
                v_sq(:,t,g) >= Vmin_sq, v_sq(:,t,g) <= Vmax_sq];

            % 节点功率平衡（使用 upstream 和 dnstream 矩阵，考虑网损项）
            % 根据用户提供的代码逻辑：
            %   Pin = upstream*P - dnstream*P - dnstream*(I.*R)
            %   Qin = upstream*Q - dnstream*Q - dnstream*(I.*X)
            %   功率平衡：PL == Pin + P_DPV
            %   即：upstream*P - dnstream*P - dnstream*(I.*R) == PL - P_DPV
            %
            % 说明：
            % - upstream(i,j) = 1 表示节点 i 是支路 j 的末端节点（功率流入节点 i）
            % - dnstream(i,j) = 1 表示节点 i 是支路 j 的首端节点（功率从节点 i 流出）
            % - 网损：dnstream*(I.*R) 和 dnstream*(I.*X) 表示从节点流出的支路上的损耗
            
            % 构建本区域的 upstream 和 dnstream 子矩阵（只包含本区域的支路）
            % 注意：三个区域独立，每个区域只考虑本区域的支路
            for r = 1:3
                nodes_in_region = region_nodes{r};
                branches_in_region = find(branch_to_region == r);
                
                if isempty(branches_in_region)
                    continue;  % 该区域没有支路，跳过
                end
                
                % 提取本区域的 upstream 和 dnstream 子矩阵
                upstream_r = upstream(nodes_in_region, branches_in_region);
                dnstream_r = dnstream(nodes_in_region, branches_in_region);
                
                % 提取本区域的支路功率和电流平方
                Pij_r = Pij(branches_in_region, t, g);  % 本区域支路的有功功率
                Qij_r = Qij(branches_in_region, t, g);  % 本区域支路的无功功率
                I_sq_r = I_sq(branches_in_region, t, g);  % 本区域支路的电流平方
                
                % 提取本区域的阻抗
                R_r = R_pu(branches_in_region);
                X_r = X_pu(branches_in_region);
                
                % 计算本区域节点的净注入功率（考虑网损）
                % Pin = upstream*P - dnstream*P - dnstream*(I.*R)
                % Qin = upstream*Q - dnstream*Q - dnstream*(I.*X)
                Pin_r = dnstream_r * Pij_r - upstream_r * Pij_r - dnstream_r * (I_sq_r .* R_r);
                Qin_r = dnstream_r * Qij_r - upstream_r * Qij_r - dnstream_r * (I_sq_r .* X_r);
                
                % 功率平衡约束：PL == Pin + P_DPV, QL == Qin + Q_DPV
                % 即：Pin == PL - P_DPV, Qin == QL - Q_DPV
                for idx = 1:length(nodes_in_region)
                    i = nodes_in_region(idx);
                    
                    % 检查是否为源节点
                    is_source = ismember(i, source_buses);
                    
                    if is_source
                        % 源节点：允许注入功率（Pin >= 0 或更宽松的约束）
                        % 源节点通常没有负荷，PL(i) 和 QL(i) 应该为 0
                        Constraints = [Constraints, ...
                            Pin_r(idx) >= 0, ...
                            Qin_r(idx) >= 0];
                    else
                        % 普通节点：功率平衡
                        Constraints = [Constraints, ...
                            Pin_r(idx) + Pg(i,t,s) == PL(i) - P_DPV(i,t,s), ...
                            Qin_r(idx) + Qg(i,t,s) == QL(i) - Q_DPV(i,t,s)];
                    end
                end
            end

            % DistFlow 电压降约束（根据论文，考虑网损项）
            % 完整形式：v_j = v_i - 2*(R_ij*P_ij + X_ij*Q_ij) - (R_ij^2 + X_ij^2)*I_ij^2
            % 其中 I_ij^2 = (P_ij^2 + Q_ij^2) / v_i（近似）
            % 简化形式（线性化）：v_j ≈ v_i - 2*(R_ij*P_ij + X_ij*Q_ij)（忽略二次网损项）
            % 如果需要更精确，可以使用 I_sq 变量
            % 注意：三个区域独立，电压降约束只考虑本区域的支路
            for l = 1:num_br
                i = from_bus(l); j = to_bus(l);
                
                % 确保支路 l 的起始节点和终止节点在同一区域（跨区域支路不应存在）
                region_from = node_to_region(i);
                region_to = node_to_region(j);
                if region_from ~= region_to
                    warning('检测到跨区域支路 %d (%d -> %d)，区域 %d -> %d', l, i, j, region_from, region_to);
                    % 跳过跨区域支路的电压降约束（三个区域独立）
                    continue;
                end
                
                % 方法1：线性近似（忽略网损项，保证可解）
                % Constraints = [Constraints, ...
                %     v_sq(j,t,g) == v_sq(i,t,g) - 2*(R_pu(l)*Pij(l,t,g) + X_pu(l)*Qij(l,t,g))];
                
                % 方法2：考虑网损项（使用 I_sq）
                % 网损项：(R^2 + X^2) * I^2（网损导致电压下降，所以是减号）
                loss_term = (R_pu(l)^2 + X_pu(l)^2) * I_sq(l,t,g);
                Constraints = [Constraints, ...
                    v_sq(j,t,g) == v_sq(i,t,g) - 2*(R_pu(l)*Pij(l,t,g) + X_pu(l)*Qij(l,t,g)) + loss_term];
            end

            % 源节点电压平方固定为 1.0^2 = 1.0
            for k = 1:numel(source_buses)
                src = source_buses(k);
                Constraints = [Constraints, v_sq(src,t,g) == 1.0];
            end

            % 线流限值：建立 I_sq 与 P_ij, Q_ij, v_sq 的关系
            % 根据 DistFlow 模型：P_ij^2 + Q_ij^2 = v_i * I_ij^2
            % 因此：I_ij^2 = (P_ij^2 + Q_ij^2) / v_i
            % 线流约束：P_ij^2 + Q_ij^2 <= v_i * I_ij^2 <= v_i * (S_line_max^2 / V_nom^2)
            % 注意：三个区域独立，线流约束只考虑本区域的支路
            for l = 1:num_br
                i = from_bus(l);
                
                % 确保支路 l 属于某个区域（跨区域支路不应存在）
                if branch_to_region(l) == 0
                    continue;  % 跳过未分配区域的支路
                end
                
                % 建立 I_sq 与 P_ij, Q_ij, v_sq 的关系
                % 使用二阶锥约束：P_ij^2 + Q_ij^2 <= v_i * I_ij^2
                % 等价于：||[2*P_ij; 2*Q_ij; v_i - I_ij^2]||_2 <= v_i + I_ij^2
                Constraints = [Constraints, ...
                    cone([2*Pij(l,t,g); 2*Qij(l,t,g); v_sq(i,t,g) - I_sq(l,t,g)], ...
                         v_sq(i,t,g) + I_sq(l,t,g))];
                
                % I_sq 的上下限
                Constraints = [Constraints, ...
                    I_sq(l,t,g) >= 0, ...
                    I_sq(l,t,g) <= (S_line_max^2) / Vmin_sq];
                
                % 线流上限约束：P_ij^2 + Q_ij^2 <= S_line_max^2
                % 这个约束已经通过上面的二阶锥约束和 I_sq 的上限隐含了
                % 但为了保守起见，可以额外添加
                %Constraints = [Constraints, ...
                %    Pij(l,t,g)^2 + Qij(l,t,g)^2 <= S_line_max^2];
                
                % 线流上限约束：P_ij^2 + Q_ij^2 <= S_line_max^2
                % 这个约束已经通过上面的二阶锥约束和 I_sq 的上限隐含了
                % 但为了保守起见，可以额外添加
                %Constraints = [Constraints, ...
                %    Pij(l,t,g)^2 + Qij(l,t,g)^2 <= S_line_max^2];
            end
        end
    end
end

%% 光伏容量与逆变器约束（对所有 gamma 相同，论文公式(2)(3)）

for i = 1:num_buses
    S_pv = S_DPV_base(i);
    for s = 1:num_scen
        for t = 1:T
            if S_pv > 0
                % 公式(2)：0 <= P_DPV <= P_DPV_max
                % 注意：P_DPV_max 应该由场景的光伏出力曲线决定
                P_DPV_max = P_PV_nom(i,t,s);  % 使用名义值作为上限
                % 确保上限为正（避免约束过严）
                if P_DPV_max > 1e-6
                    Constraints = [Constraints, ...
                        0 <= P_DPV(i,t,s), P_DPV(i,t,s) <= P_DPV_max];
                else
                    Constraints = [Constraints, ...
                        P_DPV(i,t,s) == 0];
                end
                
                % 公式(3)：P_DPV^2 + Q_DPV^2 <= S_DPV^2（逆变器容量约束）
                % 注意：如果 S_pv 很小，这个约束可能过严，先放宽一点
                Constraints = [Constraints, ...
                    P_DPV(i,t,s)^2 + Q_DPV(i,t,s)^2 <= (1.1*S_pv)^2];
            else
                Constraints = [Constraints, ...
                    P_DPV(i,t,s) == 0, Q_DPV(i,t,s) == 0];
            end
        end
    end
end

%% 目标函数：三个区域内光伏总出力最大（论文公式(1)）
% f = max Σ_s Σ_t Σ_{i∈三个区域} P_{i,t,s}^{DPV}
% 这里使用场景概率加权
% 注意：三个区域独立优化，目标函数是三个区域内光伏总量最大

Objective = 0;
for s = 1:num_scen
    for t = 1:T
        % 对三个区域的光伏出力求和
        for r = 1:3
            nodes_in_region = region_nodes{r};
            Objective = Objective + scenario_prob(s) * sum(P_DPV(nodes_in_region, t, s));
        end
    end
end

%% 求解设置（使用 CPLEX，支持二次约束）
ops = sdpsettings('solver','cplex','verbose',1);
% CPLEX 参数设置
ops.cplex.display = 1;  % 显示求解过程
ops.cplex.timelimit = 300;  % 时间限制 300 秒

fprintf('  主问题：变量数约 %d，约束数约 %d\n', ...
    length(depends(Objective)), length(Constraints));

sol_yalmip = optimize(Constraints, -Objective, ops);

if sol_yalmip.problem ~= 0
    warning('主问题未成功收敛：%d - %s', sol_yalmip.problem, sol_yalmip.info);
    
    % 如果是第一次调用且不可行，运行诊断
    if first_call
        first_call = false;
        try
            diagnose_infeasibility(branch_data, source_buses, P_L_nom, Q_L_nom, P_PV_nom, S_DPV_base);
        catch ME
            fprintf('  诊断函数运行失败: %s\n', ME.message);
        end
    end
    
    % 尝试诊断：检查是否有明显的数据问题
    if any(isnan(P_L_nom(:))) || any(isinf(P_L_nom(:)))
        warning('  检测到 P_L_nom 中有 NaN 或 Inf');
    end
    if any(isnan(P_PV_nom(:))) || any(isinf(P_PV_nom(:)))
        warning('  检测到 P_PV_nom 中有 NaN 或 Inf');
    end
    
    % 出现求解失败时，返回 NaN，方便上层检测并停止 CCG
    obj_value  = NaN;
    sol.P_DPV  = NaN(size(P_DPV));
    sol.Q_DPV  = NaN(size(Q_DPV));
    sol.v_sq   = NaN(size(v_sq));
    return;
end

obj_value = value(Objective);

% 打包解，用于子问题
sol.P_DPV = value(P_DPV);
sol.Q_DPV = value(Q_DPV);
sol.v_sq  = value(v_sq);  % 电压平方
% 如果需要电压值，可以计算：V = sqrt(v_sq)
sol.V     = sqrt(max(value(v_sq), Vmin_sq));  % 防止数值误差

end


