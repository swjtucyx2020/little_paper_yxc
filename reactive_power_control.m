function [Q_control, result] = reactive_power_control(...
    network_topology, P_load, Q_load, P_pv, V_base)
%% 无功控制优化
% 功能：优化无功功率控制，提升电压质量
% 
% 输入：
%   network_topology - 网络拓扑
%   P_load, Q_load - 负荷功率
%   P_pv - 光伏出力
%   V_base - 基准电压
% 
% 输出：
%   Q_control - 无功控制量
%   result - 控制结果

fprintf('  执行无功控制优化...\n');

num_nodes = length(network_topology.nodes);
num_pv_nodes = length(network_topology.pv_nodes);

% 初始化无功控制量
Q_control = zeros(num_pv_nodes, 1);

% 计算净负荷（负荷 - 光伏）
P_net = zeros(num_nodes, 1);
Q_net = zeros(num_nodes, 1);

% 将负荷分配到对应节点
load_nodes = network_topology.load_nodes;
for i = 1:length(load_nodes)
    if i <= length(P_load)
        P_net(load_nodes(i)) = P_load(i);
        Q_net(load_nodes(i)) = Q_load(i);
    end
end

% 将光伏出力分配到对应节点
pv_nodes = network_topology.pv_nodes;
for i = 1:length(pv_nodes)
    if i <= length(P_pv)
        P_net(pv_nodes(i)) = P_net(pv_nodes(i)) - P_pv(i);
    end
end

% 无功控制优化
% 目标：维持电压在合理范围内（通常0.95-1.05 pu）
V_min = 0.95;
V_max = 1.05;

% 使用简单的无功控制策略
% 如果电压偏低，增加无功注入；如果电压偏高，减少无功注入
% 这里使用简化的控制策略，实际应使用优化算法

% 估算初始电压（简化计算）
V_estimated = ones(num_nodes, 1) * 1.0;  % 初始假设为1.0 pu

% 根据净功率调整电压估计
for i = 1:num_nodes
    if P_net(i) > 0  % 净负荷为正（消耗功率）
        V_estimated(i) = V_estimated(i) - 0.02 * P_net(i);
    elseif P_net(i) < 0  % 净负荷为负（注入功率）
        V_estimated(i) = V_estimated(i) + 0.02 * abs(P_net(i));
    end
end

% 计算需要的无功控制量
for i = 1:num_pv_nodes
    node_idx = pv_nodes(i);
    if node_idx <= length(V_estimated)
        if V_estimated(node_idx) < V_min
            % 电压偏低，需要注入无功
            Q_control(i) = (V_min - V_estimated(node_idx)) * 0.5;
        elseif V_estimated(node_idx) > V_max
            % 电压偏高，需要吸收无功
            Q_control(i) = -(V_estimated(node_idx) - V_max) * 0.5;
        end
        
        % 限制无功控制范围（通常为有功功率的±30%）
        if i <= length(P_pv)
            Q_max = 0.3 * P_pv(i);
            Q_control(i) = max(-Q_max, min(Q_max, Q_control(i)));
        end
    end
end

% 保存结果
result = struct();
result.Q_control = Q_control;
result.V_estimated = V_estimated;
result.num_controlled_nodes = num_pv_nodes;
result.control_range = [min(Q_control), max(Q_control)];

fprintf('  无功控制完成，控制节点数: %d\n', result.num_controlled_nodes);

end


