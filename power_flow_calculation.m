function [voltage_profile, result] = power_flow_calculation(...
    network_topology, branch_data, P_load, Q_load, P_pv, Q_control, V_base)
%% 潮流计算
% 功能：计算配电网潮流，得到各节点电压
% 
% 输入：
%   network_topology - 网络拓扑
%   branch_data - 支路数据
%   P_load, Q_load - 负荷功率
%   P_pv - 光伏出力
%   Q_control - 无功控制量
%   V_base - 基准电压
% 
% 输出：
%   voltage_profile - 电压分布
%   result - 潮流计算结果

fprintf('  执行潮流计算...\n');

num_nodes = length(network_topology.nodes);
S_base = 10;  % MVA

% 初始化节点功率
P_node = zeros(num_nodes, 1);
Q_node = zeros(num_nodes, 1);

% 分配负荷功率
load_nodes = network_topology.load_nodes;
for i = 1:min(length(load_nodes), length(P_load))
    P_node(load_nodes(i)) = P_load(i);
    Q_node(load_nodes(i)) = Q_load(i);
end

% 分配光伏出力（负值表示注入）
pv_nodes = network_topology.pv_nodes;
for i = 1:min(length(pv_nodes), length(P_pv))
    P_node(pv_nodes(i)) = P_node(pv_nodes(i)) - P_pv(i);
    if i <= length(Q_control)
        Q_node(pv_nodes(i)) = Q_node(pv_nodes(i)) - Q_control(i);
    end
end

% 构建导纳矩阵
Y_matrix = build_admittance_matrix(branch_data, num_nodes, S_base, V_base);

% 前推回代法潮流计算（适用于辐射状配电网）
[voltage_profile, iterations] = forward_backward_sweep(...
    Y_matrix, P_node, Q_node, V_base, num_nodes);

% 计算支路功率流
branch_power = calculate_branch_power(voltage_profile, branch_data, ...
    network_topology, S_base, V_base);

% 保存结果
result = struct();
result.voltage_profile = voltage_profile;
result.P_node = P_node;
result.Q_node = Q_node;
result.branch_power = branch_power;
result.iterations = iterations;
result.V_min = min(voltage_profile);
result.V_max = max(voltage_profile);
result.V_avg = mean(voltage_profile);

fprintf('  潮流计算完成，迭代次数: %d, 电压范围: [%.3f, %.3f] pu\n', ...
    iterations, result.V_min, result.V_max);

end

function Y_matrix = build_admittance_matrix(branch_data, num_nodes, S_base, V_base)
%% 构建导纳矩阵
Z_base = V_base^2 / S_base;  % 基准阻抗

Y_matrix = zeros(num_nodes, num_nodes);

for i = 1:size(branch_data, 1)
    from = branch_data(i, 1);
    to = branch_data(i, 2);
    R = branch_data(i, 3) * branch_data(i, 5);  % 总电阻 (ohm)
    X = branch_data(i, 4) * branch_data(i, 5);  % 总电抗 (ohm)
    
    if from > 0 && from <= num_nodes && to > 0 && to <= num_nodes
        Z = (R + 1j*X) / Z_base;  % 标幺值阻抗
        Y = 1 / Z;  % 导纳
        
        Y_matrix(from, to) = Y_matrix(from, to) - Y;
        Y_matrix(to, from) = Y_matrix(to, from) - Y;
        Y_matrix(from, from) = Y_matrix(from, from) + Y;
        Y_matrix(to, to) = Y_matrix(to, to) + Y;
    end
end

end

function [voltage, iterations] = forward_backward_sweep(...
    Y_matrix, P_node, Q_node, V_base, num_nodes)
%% 前推回代法潮流计算
max_iterations = 100;
tolerance = 1e-6;

% 初始化电压（标幺值）
voltage = ones(num_nodes, 1) * (1.0 + 0j);  % 假设初始电压为1.0 pu

% 假设节点1为平衡节点（主电源）
source_node = 1;
voltage(source_node) = 1.0 + 0j;  % 保持为1.0 pu

for iter = 1:max_iterations
    voltage_old = voltage;
    
    % 回代过程：从电源节点向负荷节点计算电流
    I_node = zeros(num_nodes, 1);
    for i = 1:num_nodes
        if i ~= source_node
            S = (P_node(i) + 1j*Q_node(i)) / 10;  % 转换为标幺值（假设S_base=10MVA）
            if abs(voltage(i)) > 1e-10
                I_node(i) = conj(S / voltage(i));
            end
        end
    end
    
    % 前推过程：从电源节点向负荷节点更新电压
    % 简化计算：使用导纳矩阵
    for i = 1:num_nodes
        if i ~= source_node
            V_sum = 0;
            for j = 1:num_nodes
                if j ~= i && abs(Y_matrix(i, j)) > 1e-10
                    V_sum = V_sum + Y_matrix(i, j) * voltage(j);
                end
            end
            if abs(Y_matrix(i, i)) > 1e-10
                voltage(i) = (I_node(i) - V_sum) / Y_matrix(i, i);
            end
        end
    end
    
    % 检查收敛
    error = max(abs(voltage - voltage_old));
    if error < tolerance
        break;
    end
end

iterations = iter;

end

function branch_power = calculate_branch_power(voltage_profile, branch_data, ...
    network_topology, S_base, V_base)
%% 计算支路功率流
num_branches = size(branch_data, 1);
branch_power = zeros(num_branches, 2);  % [P, Q]

Z_base = V_base^2 / S_base;

for i = 1:num_branches
    from = branch_data(i, 1);
    to = branch_data(i, 2);
    
    if from > 0 && from <= length(voltage_profile) && ...
       to > 0 && to <= length(voltage_profile)
        R = branch_data(i, 3) * branch_data(i, 5) / Z_base;
        X = branch_data(i, 4) * branch_data(i, 5) / Z_base;
        Z = R + 1j*X;
        
        V_from = voltage_profile(from);
        V_to = voltage_profile(to);
        I = (V_from - V_to) / Z;
        
        S = V_from * conj(I);
        branch_power(i, 1) = real(S) * S_base;  % MW
        branch_power(i, 2) = imag(S) * S_base;  % MVar
    end
end

end


