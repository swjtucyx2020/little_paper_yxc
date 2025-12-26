function main_dr_ccg()
%% 分布鲁棒 + CCG + 联络线重构（骨架实现）
% 在 main_reproduction（确定性 DistFlow 模板）基础上，增加：
%  - 1 / ∞ 范数不确定集（对负荷 / 光伏的时序曲线缩放）
%  - CCG 外循环（主问题 + 对手子问题）
%  - 联络线二进制开关变量（转供重构）
%
% 说明：
%  - 本文件是“可跑通”的骨架实现，细节（尤其子问题）可根据论文公式再逐步精细化；
%  - 不会改动你已有的 main_reproduction.m，方便对比与回退。

clear; clc; close all;
yalmip('clear');

fprintf('========== DR + CCG + 重构（骨架版） ==========\n\n');

%% 1. 基础数据（沿用你的 99 节点 + 日曲线 + 节点负荷）

[branch_data, source_buses, num_buses, region_nodes, upstream, dnstream] = build_99bus_network();
[P_L_base, Q_L_base, S_DPV_base, load_buses, pv_buses] = init_bus_data(num_buses, source_buses);
[load_profile, pv_profile, scenario_prob, T] = daily_profiles_template();

num_scen = size(load_profile, 1);      % 场景数（=4）
num_br   = size(branch_data, 1);

from_bus = branch_data(:, 1);
to_bus   = branch_data(:, 2);
R_pu     = branch_data(:, 3);
X_pu     = branch_data(:, 4);

% 名义 3D 张量：i × t × s
P_L_nom  = zeros(num_buses, T, num_scen);
Q_L_nom  = zeros(num_buses, T, num_scen);
P_PV_nom = zeros(num_buses, T, num_scen);
for s = 1:num_scen
    for t = 1:T
        P_L_nom(:, t, s)  = P_L_base   * load_profile(s, t);
        Q_L_nom(:, t, s)  = Q_L_base   * load_profile(s, t);
        P_PV_nom(:, t, s) = S_DPV_base * pv_profile(s, t);
    end
end

%% 2. 不确定性集参数（1 / ∞ 范数半径，可按论文调）

rho1_L    = 0.3;    % 负荷 1-范数半径（示例）
rhoInf_L  = 0.2;    % 负荷 ∞-范数半径
rho1_PV   = 0.3;    % 光伏 1-范数半径
rhoInf_PV = 0.2;    % 光伏 ∞-范数半径

% CCG 中的扰动集 Gamma：每个元素 gamma = struct('uL', T×num_scen, 'uPV', T×num_scen)
Gamma = {};
gamma0.uL  = ones(T, num_scen);
gamma0.uPV = ones(T, num_scen);
Gamma{end+1} = gamma0;

maxIter       = 10;     % 最大迭代次数
eps_violation = 1e-3;   % 收敛判据（最坏违背度）

%% 3. 迭代求解：主问题 + 子问题

for iter = 1:maxIter
    fprintf('\n==== CCG 迭代 %d ====\n', iter);

    % 3.1 主问题：给定当前 Gamma，求“最优策略”（P_DPV, Q_DPV, 开关等）
    % 为避免行继续符引起的语法问题，这里将参数写在一行
    [obj_MP, MP_solution] = solve_master_problem( ...
        branch_data, source_buses, P_L_nom, Q_L_nom, P_PV_nom, ...
        S_DPV_base, Gamma, scenario_prob, region_nodes, upstream, dnstream);

    fprintf('  主问题目标值（期望光伏总出力）: %.4f\n', obj_MP);

    if isnan(obj_MP)
        fprintf('  主问题未收敛或求解失败，停止 CCG。\n');
        return;
    end

    % 3.2 对手子问题：在完整不确定集内找“最坏扰动”
    [gamma_new, worst_viol] = solve_adversarial_subproblem(...
        MP_solution, P_L_nom, Q_L_nom, P_PV_nom, ...
        rho1_L, rhoInf_L, rho1_PV, rhoInf_PV);

    fprintf('  子问题最坏违背度: %.4e\n', worst_viol);

    if worst_viol <= eps_violation
        fprintf('\nCCG 收敛，当前策略为 DR-可行解（骨架）。\n');
        break;
    else
        Gamma{end+1} = gamma_new;   % 添加新扰动
    end
end

%% 4. 简单结果输出（从最后一次主问题中提取）

P_DPV_opt = MP_solution.P_DPV;

hosting_per_scen = zeros(num_scen, 1);
for s = 1:num_scen
    hosting_per_scen(s) = sum(sum(P_DPV_opt(:, :, s), 1), 2);  % MW·h
end

fprintf('\n========== CCG 结果摘要 ==========\n');
for s = 1:num_scen
    fprintf('场景 %d: 全网日总光伏发电量 ≈ %.2f MWh\n', s, hosting_per_scen(s));
end

% 按区域输出各区域的光伏消纳量
fprintf('\n各区域光伏消纳量（场景1）：\n');
for r = 1:3
    region_pv = sum(sum(P_DPV_opt(region_nodes{r}, :, 1), 1), 2);
    fprintf('  区域%d（电源节点%d）: %.2f MWh\n', r, source_buses(r), region_pv);
end
fprintf('==================================\n');

end


