%% 考虑转供重构和无功控制的分布式光伏承载能力提升策略（优化建模版）
% 复现论文：考虑转供重构和无功控制的分布式光伏承载能力提升策略_杨毅
%
% 本版本不再“先算潮流再分析”，而是直接用 YALMIP + Gurobi/CPLEX
% 构建一个基于 DistFlow 的优化模型：
%   - 网络：99 节点（3×33）辐射网络（见 build_99bus_network）
%   - 时间：24 个时段（典型日曲线，见 daily_profiles_template）
%   - 场景：4 种典型场景（对应图4，可在 daily_profiles_template 中替换数值）
%   - 目标：在满足 DistFlow、电压/线流约束等前提下，最大化全日 DPV 有功发电量
%
% 当前为“确定性优化”模板，后续可在此基础上加入 1 范数 / ∞ 范数不确定集和 CCG。

clear; clc; close all;
yalmip('clear');

fprintf('========== 基于 DistFlow 的优化建模（确定性模板） ==========\n\n');

%% 1. 网络与基础数据

% 99 节点拓扑（3×33），见 build_99bus_network.m
[branch_data, source_buses, num_buses] = build_99bus_network();
num_branches = size(branch_data, 1);

% 基准量（可根据论文调整）
V_base = 12.66;   % kV
S_base = 10;      % MVA

% 节点基准负荷 / 光伏装机（可在 init_bus_data.m 中细调）
[P_L_base, Q_L_base, S_DPV_base, load_buses, pv_buses] = init_bus_data(num_buses, source_buses);

% 典型日 4×24 场景时间曲线（请在 daily_profiles_template.m 中替换为图4数据）
[load_profile, pv_profile, scenario_prob, T] = daily_profiles_template();
num_scenarios = size(load_profile, 1);  % = 4

%% 2. 预计算：各场景 / 各时段的名义负荷和光伏（用于参考）

% 三维张量：i × t × s
P_L_nom   = zeros(num_buses, T, num_scenarios);
Q_L_nom   = zeros(num_buses, T, num_scenarios);
P_DPV_nom = zeros(num_buses, T, num_scenarios);

for s = 1:num_scenarios
    for t = 1:T
        P_L_nom(:, t, s)   = P_L_base   * load_profile(s, t);
        Q_L_nom(:, t, s)   = Q_L_base   * load_profile(s, t);
        P_DPV_nom(:, t, s) = S_DPV_base * pv_profile(s, t);
    end
end

%% 3. YALMIP 变量定义（线性 DistFlow 模型）

% 电压（标幺），按节点 / 时段 / 场景
V = sdpvar(num_buses, T, num_scenarios, 'full');

% 支路潮流（标幺，基于 S_base、V_base）
P_ij = sdpvar(num_branches, T, num_scenarios, 'full');
Q_ij = sdpvar(num_branches, T, num_scenarios, 'full');

% 节点光伏有功 / 无功（标幺），作为优化变量（可在名义值附近浮动）
P_DPV = sdpvar(num_buses, T, num_scenarios, 'full');
Q_DPV = sdpvar(num_buses, T, num_scenarios, 'full');

% 简化：暂不显式建模开关状态，默认 99 节点网络保持辐射结构

Constraints = [];

% 电压上下限
Vmin = 0.95;
Vmax = 1.05;

% 线流限值（标幺），示例：每条支路 5 MVA / 10 MVA_base = 0.5 pu
S_line_max_pu = 0.5;

% 便利索引
from_bus = branch_data(:, 1);
to_bus   = branch_data(:, 2);
R_pu     = branch_data(:, 3);
X_pu     = branch_data(:, 4);

%% 4. 约束：DistFlow + 功率平衡 + 电压 / 线流 / 光伏容量

for s = 1:num_scenarios
    for t = 1:T
        % 4.1 电压限值
        Constraints = [Constraints, V(:, t, s) >= Vmin, V(:, t, s) <= Vmax];

        % 4.2 DistFlow 线性近似：
        %     V_j = V_i - (R_ij * P_ij + X_ij * Q_ij) / V_base_pu
        % 这里假设 V_base_pu = 1.0，使用标幺阻抗
        for l = 1:num_branches
            i = from_bus(l);
            j = to_bus(l);
            Constraints = [Constraints, ...
                V(j, t, s) == V(i, t, s) - (R_pu(l) * P_ij(l, t, s) + X_pu(l) * Q_ij(l, t, s))];
        end

        % 4.3 节点功率平衡（忽略损耗的线性近似，损耗可通过附加项再加）
        % 对每个节点 i：
        %   sum_{父支路} P_in - sum_{子支路} P_out = P_L(i) - P_DPV(i)
        for i = 1:num_buses
            % 本时段本场景下的名义负荷 / 光伏
            PL = P_L_nom(i, t, s);
            QL = Q_L_nom(i, t, s);

            % 进入节点 i 的支路索引
            in_branches  = find(to_bus   == i);
            % 离开节点 i 的支路索引
            out_branches = find(from_bus == i);

            % 有功平衡
            Constraints = [Constraints, ...
                sum(P_ij(in_branches,  t, s)) - sum(P_ij(out_branches, t, s)) ...
                == PL - P_DPV(i, t, s)];

            % 无功平衡
            Constraints = [Constraints, ...
                sum(Q_ij(in_branches,  t, s)) - sum(Q_ij(out_branches, t, s)) ...
                == QL - Q_DPV(i, t, s)];
        end

        % 4.4 光伏容量与逆变器容量约束
        for i = 1:num_buses
            S_pv_i = S_DPV_base(i);
            if S_pv_i > 0
                % 光伏有功不超过装机 & 不为负
                Constraints = [Constraints, ...
                    0 <= P_DPV(i, t, s) <= S_pv_i];

                % 逆变器容量约束：P^2 + Q^2 <= S^2（线性化可选）
                % 这里给出二次约束形式，Gurobi/CPLEX 可以处理 SOCP
                Constraints = [Constraints, ...
                    P_DPV(i, t, s)^2 + Q_DPV(i, t, s)^2 <= (1.1 * S_pv_i)^2];
            else
                % 非光伏节点，强制输出为 0
                Constraints = [Constraints, P_DPV(i, t, s) == 0, Q_DPV(i, t, s) == 0];
            end
        end

        % 4.5 线流限值：sqrt(P^2 + Q^2) <= S_line_max_pu
        for l = 1:num_branches
            Constraints = [Constraints, ...
                P_ij(l, t, s)^2 + Q_ij(l, t, s)^2 <= S_line_max_pu^2];
        end

        % 4.6 源节点电压固定为 1.0 pu（可选）
        for k = 1:numel(source_buses)
            src = source_buses(k);
            Constraints = [Constraints, V(src, t, s) == 1.0];
        end
    end
end

%% 5. 目标函数：加权最大化全网全日光伏有功输出

Objective = 0;
for s = 1:num_scenarios
    for t = 1:T
        % 所有节点光伏有功之和（可只对 pv_buses 求和）
        Objective = Objective + scenario_prob(s) * sum(P_DPV(:, t, s));
    end
end

%% 6. 求解设置（优先 Gurobi，其次 CPLEX，再退回默认求解器）

ops = sdpsettings('verbose', 1);

try
    ops.solver = 'gurobi';
    sol = optimize(Constraints, -Objective, ops);
catch
    try
        ops.solver = 'cplex';
        sol = optimize(Constraints, -Objective, ops);
    catch
        warning('Gurobi / CPLEX 不可用，使用 YALMIP 默认求解器。');
        ops = sdpsettings('verbose', 1);
        sol = optimize(Constraints, -Objective, ops);
    end
end

if sol.problem ~= 0
    warning('优化未成功收敛，YALMIP 返回代码：%d - %s', sol.problem, sol.info);
else
    fprintf('优化求解成功。\n');
end

%% 7. 结果提取与简单分析（可根据论文图表进一步整理输出）

P_DPV_opt = value(P_DPV);
V_opt     = value(V);

% 计算每个场景的总光伏发电量（MW·h，假设每时段 1 小时）
hosting_per_scenario = zeros(num_scenarios, 1);
for s = 1:num_scenarios
    hosting_per_scenario(s) = sum(sum(P_DPV_opt(:, :, s), 1), 2);  % 所有节点、24 时段
end

fprintf('\n========== 结果摘要 ==========\n');
for s = 1:num_scenarios
    fprintf('场景 %d: 全网日总光伏发电量 ≈ %.2f MWh\n', s, hosting_per_scenario(s));
end

% 简单画一条典型场景下（例如场景1）某几个节点的电压曲线 / 光伏出力
scenario_plot = 1;

figure('Name', '典型场景下电压与光伏出力', 'Position', [100, 100, 1200, 500]);
subplot(1,2,1);
plot(1:T, squeeze(V_opt(2, :, scenario_plot)), '-o', 'LineWidth', 1.5); hold on;
plot(1:T, squeeze(V_opt(end, :, scenario_plot)), '-s', 'LineWidth', 1.5);
xlabel('时段 t'); ylabel('电压 (pu)');
title(sprintf('场景 %d 节点电压示例', scenario_plot));
grid on; legend('节点2', sprintf('节点%d', num_buses), 'Location', 'best');

subplot(1,2,2);
plot(1:T, squeeze(sum(P_DPV_opt(:, :, scenario_plot), 1)), '-^', 'LineWidth', 1.5);
xlabel('时段 t'); ylabel('光伏总有功出力 (MW)');
title(sprintf('场景 %d 全网光伏出力', scenario_plot));
grid on;

fprintf('\n========== 确定性优化模板运行结束 ==========\n');
