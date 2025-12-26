function [gamma_new, worst_viol] = solve_adversarial_subproblem(...
    MP_solution, P_L_nom, ~, ~, ...
    rho1_L, rhoInf_L, rho1_PV, rhoInf_PV)
%% 对手子问题：在 1 / ∞ 范数不确定集内寻找"最坏扰动"
% 根据论文，子问题应该检查在主问题解下是否存在约束违反
% 
% 1 范数约束：||u - 1||_1 <= rho1  （线性化：sum(|u_t - 1|) <= rho1）
% ∞ 范数约束：||u - 1||_inf <= rhoInf  （线性化：|u_t - 1| <= rhoInf, for all t）

[~,T,num_scen] = size(P_L_nom);

uL  = sdpvar(T, num_scen, 'full');   % 负荷缩放系数
uPV = sdpvar(T, num_scen, 'full');   % 光伏缩放系数

% 辅助变量：用于线性化 1 范数约束
uL_pos  = sdpvar(T, num_scen, 'full');  % |uL - 1| 的正部
uL_neg  = sdpvar(T, num_scen, 'full');  % |uL - 1| 的负部
uPV_pos = sdpvar(T, num_scen, 'full');  % |uPV - 1| 的正部
uPV_neg = sdpvar(T, num_scen, 'full');  % |uPV - 1| 的负部

Constraints = [];

% 1 范数和 ∞ 范数不确定集约束（线性化形式）
for s = 1:num_scen
    % 1 范数约束：sum(|u - 1|) <= rho1
    % 通过 u = 1 + u_pos - u_neg, u_pos >= 0, u_neg >= 0 线性化
    Constraints = [Constraints, ...
        uL(:,s) == 1 + uL_pos(:,s) - uL_neg(:,s), ...
        uL_pos(:,s) >= 0, uL_neg(:,s) >= 0, ...
        sum(uL_pos(:,s) + uL_neg(:,s)) <= rho1_L];
    
    Constraints = [Constraints, ...
        uPV(:,s) == 1 + uPV_pos(:,s) - uPV_neg(:,s), ...
        uPV_pos(:,s) >= 0, uPV_neg(:,s) >= 0, ...
        sum(uPV_pos(:,s) + uPV_neg(:,s)) <= rho1_PV];
    
    % ∞ 范数约束：|u_t - 1| <= rhoInf, for all t
    % 即：-rhoInf <= u_t - 1 <= rhoInf
    Constraints = [Constraints, ...
        uL(:,s) >= 1 - rhoInf_L, uL(:,s) <= 1 + rhoInf_L, ...
        uPV(:,s) >= 1 - rhoInf_PV, uPV(:,s) <= 1 + rhoInf_PV];
end

% 违背度定义：检查在主问题解下，扰动后的系统是否违反约束
% 这里使用简化的指标：最大化"净负荷增加"（负荷增加 + 光伏减少）
% 更精确的做法是重新求解 DistFlow，检查电压/线流越限，但计算量大
P_DPV = MP_solution.P_DPV;   % 上一轮主问题的光伏决策（固定）

violation = 0;
for s = 1:num_scen
    for t = 1:T
        PL_nom  = P_L_nom(:,t,s);
        
        % 扰动下的净负荷（负荷增加，光伏减少）
        % 注意：uL > 1 表示负荷增加，uPV < 1 表示光伏减少
        Pnet_perturbed = sum(PL_nom .* uL(t,s)) - sum(P_DPV(:,t,s) .* uPV(t,s));
        Pnet_nominal   = sum(PL_nom) - sum(P_DPV(:,t,s));
        
        % 违背度：净负荷增加量（越大越"坏"）
        violation = violation + (Pnet_perturbed - Pnet_nominal);
    end
end

%% 求解设置
ops = sdpsettings('solver','cplex','verbose',0);
% 修正 Gurobi 参数设置，避免参数值错误
ops.gurobi.TuneTimeLimit = 0;  % 设置为 0 而不是 -1
ops.gurobi.TuneOutput = 0;     % 禁用调优输出
ops.gurobi.OutputFlag = 0;     % 禁用求解输出（因为 verbose=0）

sol = optimize(Constraints, -violation, ops);   % 最大化 violation

if sol.problem ~= 0
    warning('子问题未成功收敛：%d - %s', sol.problem, sol.info);
    gamma_new.uL  = NaN(size(uL));
    gamma_new.uPV = NaN(size(uPV));
    worst_viol    = NaN;
    return;
end

gamma_new.uL  = value(uL);
gamma_new.uPV = value(uPV);
worst_viol    = value(violation);

% 确保 worst_viol 非负（如果为负，说明没有违背）
worst_viol = max(0, worst_viol);

end
