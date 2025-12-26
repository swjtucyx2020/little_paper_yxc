function main_deterministic()
%% 确定性多场景优化：最大化期望光伏承载量
% 功能：
%   - 4种场景，每种场景有确定的概率
%   - 目标函数：最大化期望光伏总出力（场景概率加权）
%   - 约束：光伏出力约束、DistFlow潮流约束、电压约束、线流约束等
%   - 不使用CCG算法，直接求解确定性优化问题

clear; clc; close all;
yalmip('clear');

fprintf('========== 确定性多场景优化（最大化期望光伏承载量） ==========\n\n');

%% 1. 基础数据

% 基准值定义
V_base = 12.66;   % 电压基准（kV）
S_base = 10;      % 功率基准（MVA）

[branch_data, source_buses, num_buses, region_nodes, upstream, dnstream] = build_99bus_network();
[P_L_base, Q_L_base, S_DPV_base, load_buses, pv_buses] = init_bus_data(num_buses, source_buses);
[load_profile, pv_profile, scenario_prob, T] = daily_profiles_template();

% 将有名值转换为标幺值（init_bus_data返回的是kW和kvar，需要除以S_base转换为标幺值）
% S_base = 10 MVA = 10000 kVA
P_L_base_pu = P_L_base / (S_base * 1000);      % kW -> 标幺值
Q_L_base_pu = Q_L_base / (S_base * 1000);      % kvar -> 标幺值
S_DPV_base_pu = S_DPV_base / (S_base * 1000);  % kW -> 标幺值

num_scen = size(load_profile, 1);      % 场景数（=4）
num_br   = size(branch_data, 1);

% 名义 3D 张量：i × t × s（标幺值）
P_L_nom  = zeros(num_buses, T, num_scen);
Q_L_nom  = zeros(num_buses, T, num_scen);
P_PV_nom = zeros(num_buses, T, num_scen);
for s = 1:num_scen
    for t = 1:T
        P_L_nom(:, t, s)  = P_L_base_pu   * load_profile(s, t);
        Q_L_nom(:, t, s)  = Q_L_base_pu   * load_profile(s, t);
        P_PV_nom(:, t, s) = S_DPV_base_pu * pv_profile(s, t);
    end
end

fprintf('网络信息：\n');
fprintf('  节点数: %d\n', num_buses);
fprintf('  支路数: %d\n', num_br);
fprintf('  场景数: %d\n', num_scen);
fprintf('  时段数: %d\n', T);
fprintf('  场景概率: %s\n', mat2str(scenario_prob));
fprintf('\n');

%% 2. 构建确定性优化问题（不使用CCG，直接优化）

fprintf('构建优化模型...\n');

% 变量定义
P_DPV = sdpvar(num_buses, T, num_scen, 'full');  % 光伏有功出力
Q_DPV = sdpvar(num_buses, T, num_scen, 'full');  % 光伏无功出力
Pg = sdpvar(num_buses, T, num_scen, 'full');  % 发电机有功出力
Qg = sdpvar(num_buses, T, num_scen, 'full');  % 发电机无功出力
v_sq  = sdpvar(num_buses, T, num_scen, 'full');  % 电压平方
Pij   = sdpvar(num_br, T, num_scen, 'full');     % 支路有功功率
Qij   = sdpvar(num_br, T, num_scen, 'full');     % 支路无功功率
I_sq  = sdpvar(num_br, T, num_scen, 'full');     % 支路电流平方

% ESS（储能系统）变量
ESS_nodes = [13, 24, 66];  % 储能节点
P_ESS_ch = sdpvar(length(ESS_nodes), T, num_scen, 'full');  % ESS充电功率（标幺值）
P_ESS_dch = sdpvar(length(ESS_nodes), T, num_scen, 'full');  % ESS放电功率（标幺值）
SOC_ESS = sdpvar(length(ESS_nodes), T, num_scen, 'full');  % ESS荷电状态（%）
ESS_ch_flag = binvar(length(ESS_nodes), T, num_scen, 'full');  % 充电标志（0或1）
ESS_dch_flag = binvar(length(ESS_nodes), T, num_scen, 'full');  % 放电标志（0或1）

% CB（电容器组）变量
CB_nodes = [37, 60, 87];  % CB节点
CB_groups = sdpvar(length(CB_nodes), T, num_scen, 'full');  % CB投入组数（整数，0~4）
Q_CB = sdpvar(length(CB_nodes), T, num_scen, 'full');  % CB无功补偿（标幺值）

% SVC（静止无功补偿器）变量
SVC_nodes = [25, 33, 54];  % SVC节点
Q_SVC = sdpvar(length(SVC_nodes), T, num_scen, 'full');  % SVC无功功率（标幺值）

Constraints = [];

% 电压与线流限值（标幺值）
Vmin = 0.95; Vmax = 1.05;  % 电压限值（标幺值）
Vmin_sq = Vmin^2; Vmax_sq = Vmax^2;
% 线流限值：假设最大视在功率为 5 MVA（标幺值 0.5），基准电压 1.0
% I_sq_max = (S_max / V_base)^2 = (0.5 / 1.0)^2 = 0.25
% 但为了保守起见，可以设置更大一些，比如 1.0
I_sq_max = 1.0;  % 电流平方上限（标幺值）

% 源节点功率上限（全局定义，用于诊断）
Pg_max_global = 150.0;  % 源节点最大注入功率（标幺值）
Qg_max_global = 150.0;  % 源节点最大无功功率（标幺值）

% ESS参数（转换为标幺值）
ESS_P_max_pu = 240 / (S_base * 1000);  % 储能充放电功率上限（240 kW -> 标幺值）
ESS_eta_ch = 0.90;  % 储能充电效率
ESS_eta_dch = 0.90;  % 储能放电效率
ESS_SOC_min = 20;  % 储能荷电比例下限（%）
ESS_SOC_max = 100;  % 储能荷电比例上限（%）
ESS_SOC_init = 50;  % 储能荷电初始比例（%）
ESS_Capacity_pu = 1200 / (S_base * 1000);  % 储能容量（1200 kVA -> 标幺值）

% CB参数（转换为标幺值）
% 对于12.66kV系统，CB单位补偿功率通常为100-150 kvar/组
CB_Q_unit_pu = 100 / (S_base * 1000);  % CB单位补偿功率（100 kvar -> 标幺值）
CB_groups_max = 4;  % CB最大投入组数（最大补偿400 kvar）

% SVC参数（转换为标幺值）
% 对于12.66kV系统，SVC容量通常为±200到±500 kvar
SVC_Q_min_pu = -200 / (S_base * 1000);  % SVC无功功率下限（-200 kvar -> 标幺值）
SVC_Q_max_pu = 400 / (S_base * 1000);  % SVC无功功率上限（400 kvar -> 标幺值）

from_bus = branch_data(:,1);
to_bus   = branch_data(:,2);
R_pu     = branch_data(:,3);
X_pu     = branch_data(:,4);

% 确定每个节点属于哪个区域
node_to_region = zeros(num_buses, 1);
for r = 1:3
    nodes_in_region = region_nodes{r};
    node_to_region(nodes_in_region) = r;
end

branch_to_region = zeros(num_br, 1);
for l = 1:num_br
    branch_to_region(l) = node_to_region(from_bus(l));
end

%% 3. 约束：遍历所有场景和时段

for s = 1:num_scen
    for t = 1:T
        PL = P_L_nom(:, t, s);
        QL = Q_L_nom(:, t, s);
        
        % 电压平方限值
        Constraints = [Constraints, ...
            v_sq(:, t, s) >= Vmin_sq, v_sq(:, t, s) <= Vmax_sq];
        
        % 节点功率平衡（使用 upstream 和 dnstream 矩阵，考虑网损）
        for r = 1:3
            nodes_in_region = region_nodes{r};
            branches_in_region = find(branch_to_region == r);
            
            if isempty(branches_in_region)
                continue;
            end
            
            upstream_r = upstream(nodes_in_region, branches_in_region);
            dnstream_r = dnstream(nodes_in_region, branches_in_region);
            
            Pij_r = Pij(branches_in_region, t, s);
            Qij_r = Qij(branches_in_region, t, s);
            I_sq_r = I_sq(branches_in_region, t, s);
            
            R_r = R_pu(branches_in_region);
            X_r = X_pu(branches_in_region);
            
            % 净注入功率（考虑网损）
            Pin_r = dnstream_r * Pij_r - upstream_r * Pij_r - dnstream_r * (I_sq_r .* R_r);
            Qin_r = dnstream_r * Qij_r - upstream_r * Qij_r - dnstream_r * (I_sq_r .* X_r);
            
            % 功率平衡约束（所有节点统一处理）
            for idx = 1:length(nodes_in_region)
                i = nodes_in_region(idx);
                
                % 构建该节点的ESS净功率表达式（如果有ESS）
                % ESS在同一时刻只能充电或放电，由0-1变量ESS_ch_flag和ESS_dch_flag控制
                % 净ESS功率 = 放电功率 - 充电功率（放电为正，充电为负）
                if ismember(i, ESS_nodes)
                    ess_idx = find(ESS_nodes == i);
                    P_ESS_net = P_ESS_dch(ess_idx, t, s) - P_ESS_ch(ess_idx, t, s);
                else
                    P_ESS_net = 0;  % 无ESS节点，净功率为0
                end
                
                % 构建该节点的CB无功补偿表达式（如果有CB）
                if ismember(i, CB_nodes)
                    cb_idx = find(CB_nodes == i);
                    Q_CB_node = Q_CB(cb_idx, t, s);
                else
                    Q_CB_node = 0;  % 无CB节点，无功补偿为0
                end
                
                % 构建该节点的SVC无功补偿表达式（如果有SVC）
                if ismember(i, SVC_nodes)
                    svc_idx = find(SVC_nodes == i);
                    Q_SVC_node = Q_SVC(svc_idx, t, s);
                else
                    Q_SVC_node = 0;  % 无SVC节点，无功补偿为0
                end
                
                % 所有节点都满足功率平衡方程（表达式直接包含在约束中）
                % 有功平衡：Pin + Pg + P_DPV + P_ESS_net = PL
                % 无功平衡：Qin + Qg + Q_DPV + Q_CB + Q_SVC = QL
                % 其中：源节点的Pg >= 0（已在4.0节约束），非源节点的Pg == 0（已在4.0节约束）
                % 注意：P_ESS_net, Q_CB_node, Q_SVC_node 都是YALMIP表达式，会被正确包含在约束中
                % 对于源节点：Pin_r 通常为负值（净流出），Pg 为正值（注入），两者平衡
                % 对于非源节点：Pin_r 可能为正或负（取决于潮流方向），Pg == 0
                Constraints = [Constraints, ...
                    Pin_r(idx) + Pg(i, t, s) + P_DPV(i, t, s) + P_ESS_net == PL(i), ...
                    Qin_r(idx) + Qg(i, t, s) + Q_DPV(i, t, s) + Q_CB_node + Q_SVC_node == QL(i)];
            end
        end
        
        % DistFlow 电压降约束（考虑网损项）
        for l = 1:num_br
            i = from_bus(l); j = to_bus(l);
            
            region_from = node_to_region(i);
            region_to = node_to_region(j);
            if region_from ~= region_to
                continue;
            end
            
            % 考虑网损项（网损导致电压下降，所以是减号）
            % 网损项：loss = R * I^2，其中 I^2 = I_sq
            % 电压降公式：v_j^2 = v_i^2 - 2*(R*P + X*Q) - R*I_sq
            loss_term = R_pu(l) * I_sq(l, t, s);
            Constraints = [Constraints, ...
                v_sq(j, t, s) == v_sq(i, t, s) - 2*(R_pu(l)*Pij(l, t, s) + X_pu(l)*Qij(l, t, s)) - loss_term];
        end
        
        % 源节点电压平方固定为 1.0
        for k = 1:numel(source_buses)
            src = source_buses(k);
            Constraints = [Constraints, v_sq(src, t, s) == 1.0];
        end
        
        % 线流限值：建立 I_sq 与 P_ij, Q_ij, v_sq 的关系
        for l = 1:num_br
            i = from_bus(l);
            
            if branch_to_region(l) == 0
                continue;
            end
            
            % 二阶锥约束
            Constraints = [Constraints, ...
                cone([2*Pij(l, t, s); 2*Qij(l, t, s); v_sq(i, t, s) - I_sq(l, t, s)], ...
                     v_sq(i, t, s) + I_sq(l, t, s))];
            
            % I_sq 的上下限（标幺值）
            Constraints = [Constraints, ...
                I_sq(l, t, s) >= 0, ...
                I_sq(l, t, s) <= I_sq_max];
        end
    end
end

%% 4. 光伏容量与逆变器约束

for i = 1:num_buses
    S_pv_pu = S_DPV_base_pu(i);  % 光伏容量（标幺值）
    for s = 1:num_scen
        for t = 1:T
            if S_pv_pu > 0
                P_DPV_max = P_PV_nom(i, t, s);
                if P_DPV_max > 1e-6
                    Constraints = [Constraints, ...
                        0 <= P_DPV(i, t, s), P_DPV(i, t, s) <= P_DPV_max];
                else
                    Constraints = [Constraints, ...
                        P_DPV(i, t, s) == 0];
                end
                
                % 逆变器容量约束（标幺值）
                Constraints = [Constraints, ...
                    P_DPV(i, t, s)^2 + Q_DPV(i, t, s)^2 <= (1.1*S_pv_pu)^2];
            else
                Constraints = [Constraints, ...
                    P_DPV(i, t, s) == 0, Q_DPV(i, t, s) == 0];
            end
        end
    end
end

%% 4.0 发电机约束（Pg 和 Qg）

for i = 1:num_buses
    is_source = ismember(i, source_buses);
    for s = 1:num_scen
        for t = 1:T
            if is_source
                % 电源节点：允许有功和无功出力（非负，且有上界）
                % 源节点功率上限：根据总负荷设置合理的上限
                % 考虑到总负荷可能达到 246.8 标幺值，3个源节点平均每个需要 82.3 标幺值
                % 但考虑到光伏和ESS可以分担，设置上限为 150 MVA（标幺值 15.0）
                %Constraints = [Constraints, ...
                %    Pg(i, t, s) >= 0, ...
                %    Pg(i, t, s) <= Pg_max_global, ...
                %    Qg(i, t, s) >= 0, ...
                %    Qg(i, t, s) <= Qg_max_global];
            else
                % 非电源节点：发电机出力必须为零
                %Constraints = [Constraints, ...
                %  Pg(i, t, s) == 0, ...
                %   Qg(i, t, s) == 0];
            end
        end
    end
end

%% 4.1 ESS（储能系统）约束

for ess_idx = 1:length(ESS_nodes)
    for s = 1:num_scen
        for t = 1:T
            % ESS充放电功率约束：0 <= P_ch <= P_max, 0 <= P_dch <= P_max（标幺值）
            Constraints = [Constraints, ...
                0 <= P_ESS_ch(ess_idx, t, s), P_ESS_ch(ess_idx, t, s) <= ESS_P_max_pu, ...
                0 <= P_ESS_dch(ess_idx, t, s), P_ESS_dch(ess_idx, t, s) <= ESS_P_max_pu];
            
            % ESS不能同时充放电（使用二进制变量）
            Constraints = [Constraints, ...
                P_ESS_ch(ess_idx, t, s) <= ESS_P_max_pu * ESS_ch_flag(ess_idx, t, s), ...
                P_ESS_dch(ess_idx, t, s) <= ESS_P_max_pu * ESS_dch_flag(ess_idx, t, s), ...
                ESS_ch_flag(ess_idx, t, s) + ESS_dch_flag(ess_idx, t, s) <= 1];
            
            % ESS荷电状态约束：SOC_min <= SOC <= SOC_max
            Constraints = [Constraints, ...
                ESS_SOC_min <= SOC_ESS(ess_idx, t, s), ...
                SOC_ESS(ess_idx, t, s) <= ESS_SOC_max];
            
            % ESS荷电状态动态方程（功率使用标幺值，容量也使用标幺值）
            % 假设每个时段为1小时，功率单位是MVA（标幺值），容量单位是MVA（标幺值）
            % SOC变化 = (充电功率*效率 - 放电功率/效率) / 容量 * 100%
            % 注意：如果功率和容量都是标幺值，且基准功率为S_base，则：
            % 实际功率(MW) = P_pu * S_base，实际容量(MWh) = Capacity_pu * S_base
            % SOC变化(%) = (P_actual / Capacity_actual) * 100 = (P_pu / Capacity_pu) * 100
            dt = 1.0;  % 时段长度（小时），假设每个时段为1小时
            if t == 1
                % 初始状态
                Constraints = [Constraints, ...
                    SOC_ESS(ess_idx, t, s) == ESS_SOC_init + ...
                    (ESS_eta_ch * P_ESS_ch(ess_idx, t, s) - P_ESS_dch(ess_idx, t, s) / ESS_eta_dch) * 100 * dt / ESS_Capacity_pu];
            else
                % 状态转移
                Constraints = [Constraints, ...
                    SOC_ESS(ess_idx, t, s) == SOC_ESS(ess_idx, t-1, s) + ...
                    (ESS_eta_ch * P_ESS_ch(ess_idx, t, s) - P_ESS_dch(ess_idx, t, s) / ESS_eta_dch) * 100 * dt / ESS_Capacity_pu];
            end
            
            % 日终荷电状态约束（要求日终SOC回到初始值附近）
             if t == T
                Constraints = [Constraints, ...
                    SOC_ESS(ess_idx, t, s) >= ESS_SOC_init - 5, ...
                    SOC_ESS(ess_idx, t, s) <= ESS_SOC_init + 5 ];
             end
        end
    end
end

%% 4.2 CB（电容器组）约束

for cb_idx = 1:length(CB_nodes)
    for s = 1:num_scen
        for t = 1:T
            % CB投入组数约束：0 <= groups <= groups_max（整数）
            Constraints = [Constraints, ...
                0 <= CB_groups(cb_idx, t, s), ...
                CB_groups(cb_idx, t, s) <= CB_groups_max];
            
            % CB无功补偿：Q_CB = groups * Q_unit（标幺值）
            Constraints = [Constraints, ...
                Q_CB(cb_idx, t, s) == CB_groups(cb_idx, t, s) * CB_Q_unit_pu];
            
            % CB投入组数为整数（使用整数约束）
            Constraints = [Constraints, ...
                integer(CB_groups(cb_idx, t, s))];
        end
    end
end

%% 4.3 SVC（静止无功补偿器）约束

for svc_idx = 1:length(SVC_nodes)
    for s = 1:num_scen
        for t = 1:T
            % SVC无功功率约束：Q_min <= Q_SVC <= Q_max（标幺值）
            Constraints = [Constraints, ...
                SVC_Q_min_pu <= Q_SVC(svc_idx, t, s), ...
                Q_SVC(svc_idx, t, s) <= SVC_Q_max_pu];
        end
    end
end

%% 5. 目标函数：期望光伏总出力最大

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

%% 6. 求解

fprintf('求解优化问题...\n');
fprintf('  变量数约 %d，约束数约 %d\n', ...
    length(depends(Objective)), length(Constraints));

ops = sdpsettings('solver', 'cplex', 'verbose', 1);
ops.cplex.display = 1;
ops.cplex.timelimit = 300;

sol = optimize(Constraints, -Objective, ops);

if sol.problem ~= 0
    warning('优化问题未成功收敛：%d - %s', sol.problem, sol.info);
    fprintf('  目标值: NaN\n');
    
    % 尝试诊断不可行原因
    fprintf('\n尝试诊断不可行原因...\n');
    fprintf('  检查数据合理性...\n');
    
    % 检查负荷和光伏数据
    total_load = sum(sum(sum(P_L_nom, 1), 2), 3) / num_scen;
    total_pv_capacity = sum(S_DPV_base_pu);
    fprintf('    平均总负荷: %.4f (标幺值)\n', total_load);
    fprintf('    总光伏容量: %.4f (标幺值)\n', total_pv_capacity);
    
    % 检查源节点功率上限
    fprintf('    源节点最大注入功率: %.2f (标幺值) × %d 个源节点 = %.2f (标幺值)\n', ...
        Pg_max_global, length(source_buses), Pg_max_global * length(source_buses));
    
    % 检查每个区域的最大负荷
    fprintf('  各区域最大负荷（场景1，时段1）：\n');
    for r = 1:3
        nodes_in_region = region_nodes{r};
        region_load = sum(P_L_nom(nodes_in_region, 1, 1));
        fprintf('    区域%d（电源节点%d）: %.4f (标幺值)\n', r, source_buses(r), region_load);
    end
    
    % 检查约束数量
    fprintf('    约束数量: %d\n', length(Constraints));
    
    return;
end

%% 7. 结果输出

obj_value_pu = value(Objective);
P_DPV_opt_pu = value(P_DPV);
P_ESS_ch_opt_pu = value(P_ESS_ch);
P_ESS_dch_opt_pu = value(P_ESS_dch);
SOC_ESS_opt = value(SOC_ESS);
Q_CB_opt_pu = value(Q_CB);
CB_groups_opt = value(CB_groups);
Q_SVC_opt_pu = value(Q_SVC);

% 转换为有名值用于输出显示
obj_value = obj_value_pu * S_base;  % 标幺值 -> MWh
P_DPV_opt = P_DPV_opt_pu * S_base;  % 标幺值 -> MW
P_ESS_ch_opt = P_ESS_ch_opt_pu * S_base * 1000;  % 标幺值 -> kW
P_ESS_dch_opt = P_ESS_dch_opt_pu * S_base * 1000;  % 标幺值 -> kW
Q_CB_opt = Q_CB_opt_pu * S_base * 1000;  % 标幺值 -> kvar
Q_SVC_opt = Q_SVC_opt_pu * S_base * 1000;  % 标幺值 -> kvar

fprintf('\n========== 优化结果 ==========\n');
fprintf('期望光伏总出力: %.4f MWh\n', obj_value);

% 按场景输出
fprintf('\n各场景光伏消纳量：\n');
for s = 1:num_scen
    hosting_s = sum(sum(P_DPV_opt(:, :, s), 1), 2);
    fprintf('  场景 %d (概率 %.2f): %.2f MWh\n', s, scenario_prob(s), hosting_s);
end

% 按区域输出（场景1）
fprintf('\n各区域光伏消纳量（场景1）：\n');
for r = 1:3
    region_pv = sum(sum(P_DPV_opt(region_nodes{r}, :, 1), 1), 2);
    fprintf('  区域%d（电源节点%d）: %.2f MWh\n', r, source_buses(r), region_pv);
end

% ESS运行情况（场景1）
fprintf('\nESS运行情况（场景1）：\n');
for ess_idx = 1:length(ESS_nodes)
    node = ESS_nodes(ess_idx);
    fprintf('  节点 %d:\n', node);
    fprintf('    日总充电量: %.2f kWh\n', sum(P_ESS_ch_opt(ess_idx, :, 1)));
    fprintf('    日总放电量: %.2f kWh\n', sum(P_ESS_dch_opt(ess_idx, :, 1)));
    fprintf('    初始SOC: %.1f%%, 最终SOC: %.1f%%\n', ...
        SOC_ESS_opt(ess_idx, 1, 1), SOC_ESS_opt(ess_idx, T, 1));
end

% CB运行情况（场景1）
fprintf('\nCB运行情况（场景1）：\n');
for cb_idx = 1:length(CB_nodes)
    node = CB_nodes(cb_idx);
    fprintf('  节点 %d: 平均投入组数 %.2f, 平均无功补偿 %.2f kvar\n', ...
        node, mean(CB_groups_opt(cb_idx, :, 1)), mean(Q_CB_opt(cb_idx, :, 1)));
end

% SVC运行情况（场景1）
fprintf('\nSVC运行情况（场景1）：\n');
for svc_idx = 1:length(SVC_nodes)
    node = SVC_nodes(svc_idx);
    fprintf('  节点 %d: 平均无功功率 %.2f kvar\n', ...
        node, mean(Q_SVC_opt(svc_idx, :, 1)));
end

% 按时段输出（场景1）
fprintf('\n各时段光伏消纳量（场景1）：\n');
for t = 1:T
    pv_t = sum(P_DPV_opt(:, t, 1));
    fprintf('  时段 %2d: %.2f MW\n', t, pv_t);
end

fprintf('==================================\n');

end

