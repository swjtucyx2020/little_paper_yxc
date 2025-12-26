function [network_topology, result] = network_reconfiguration(...
    branch_data, num_nodes, num_load_nodes, num_source_nodes, ...
    P_load, Q_load, P_pv)
%% 网络转供重构
% 功能：确保每个负荷节点都有电源节点给其供电
% 
% 输入：
%   branch_data - 支路数据
%   num_nodes - 节点数量
%   num_load_nodes - 负荷节点数量
%   num_source_nodes - 电源节点数量
%   P_load, Q_load - 负荷功率
%   P_pv - 光伏出力
% 
% 输出：
%   network_topology - 重构后的网络拓扑
%   result - 重构结果信息

fprintf('  执行转供重构...\n');

% 初始化网络拓扑
network_topology = struct();
network_topology.nodes = 1:num_nodes;
network_topology.source_nodes = 1:num_source_nodes;  % 假设节点1为主电源

% 确保节点索引不超出范围
max_load_node = min(num_source_nodes + num_load_nodes, num_nodes);
network_topology.load_nodes = (num_source_nodes+1):max_load_node;

% 光伏节点：如果还有剩余节点，分配给光伏；否则与负荷节点重叠（实际中可能在同一节点）
remaining_nodes = num_nodes - max_load_node;
if remaining_nodes >= num_pv_nodes
    network_topology.pv_nodes = (max_load_node+1):(max_load_node+num_pv_nodes);
else
    % 如果节点不够，光伏节点与部分负荷节点重叠
    network_topology.pv_nodes = (max_load_node-remaining_nodes+1):max_load_node;
end

% 转供重构算法
% 目标：确保每个负荷节点都能从电源节点获得供电
% 方法：使用最小生成树或基于连通性的重构算法

% 构建邻接矩阵
adjacency_matrix = build_adjacency_matrix(branch_data, num_nodes);

% 检查连通性：确保所有负荷节点都能连接到电源节点
connectivity = check_connectivity(adjacency_matrix, network_topology.source_nodes, ...
    network_topology.load_nodes);

% 如果存在不连通的负荷节点，进行重构
if ~connectivity.all_connected
    fprintf('  检测到不连通的负荷节点，执行重构...\n');
    [adjacency_matrix, switch_operations] = perform_reconfiguration(...
        adjacency_matrix, network_topology, branch_data);
else
    switch_operations = [];
    fprintf('  所有负荷节点已连通，无需重构\n');
end

% 更新网络拓扑
network_topology.adjacency_matrix = adjacency_matrix;
network_topology.switch_operations = switch_operations;
network_topology.connectivity = connectivity;

% 计算重构后的网络参数
result = struct();
result.switch_operations = switch_operations;
result.num_switches = length(switch_operations);
result.all_connected = connectivity.all_connected;
result.load_nodes_connected = connectivity.load_nodes_connected;

fprintf('  转供重构完成，开关操作次数: %d\n', result.num_switches);

end

function adjacency_matrix = build_adjacency_matrix(branch_data, num_nodes)
%% 构建邻接矩阵
adjacency_matrix = zeros(num_nodes, num_nodes);

for i = 1:size(branch_data, 1)
    from = branch_data(i, 1);
    to = branch_data(i, 2);
    if from > 0 && from <= num_nodes && to > 0 && to <= num_nodes
        adjacency_matrix(from, to) = 1;
        adjacency_matrix(to, from) = 1;  % 无向图
    end
end

end

function connectivity = check_connectivity(adjacency_matrix, source_nodes, load_nodes)
%% 检查连通性
num_nodes = size(adjacency_matrix, 1);
visited = false(num_nodes, 1);

% 从电源节点开始进行BFS遍历
queue = source_nodes;
visited(source_nodes) = true;

while ~isempty(queue)
    current = queue(1);
    queue(1) = [];
    
    neighbors = find(adjacency_matrix(current, :) > 0);
    for neighbor = neighbors
        if ~visited(neighbor)
            visited(neighbor) = true;
            queue = [queue, neighbor];
        end
    end
end

% 检查所有负荷节点是否都被访问
load_nodes_connected = all(visited(load_nodes));
all_connected = all(visited);

connectivity = struct();
connectivity.visited = visited;
connectivity.load_nodes_connected = load_nodes_connected;
connectivity.all_connected = all_connected;

end

function [adjacency_matrix, switch_operations] = perform_reconfiguration(...
    adjacency_matrix, network_topology, branch_data)
%% 执行重构操作
% 使用最小生成树算法确保所有节点连通

num_nodes = length(network_topology.nodes);
source_nodes = network_topology.source_nodes;
load_nodes = network_topology.load_nodes;

% 简单的重构策略：确保从电源节点到所有负荷节点都有路径
% 这里使用简化的最小生成树方法

switch_operations = [];
visited = false(num_nodes, 1);
visited(source_nodes) = true;

% 从电源节点开始，逐步连接未访问的负荷节点
unvisited_loads = setdiff(load_nodes, find(visited));

while ~isempty(unvisited_loads)
    % 找到距离已访问节点最近的未访问负荷节点
    min_dist = inf;
    best_load = [];
    best_source = [];
    
    for load = unvisited_loads
        for source = find(visited)
            % 检查是否存在直接连接或通过其他节点的路径
            if adjacency_matrix(source, load) > 0
                best_load = load;
                best_source = source;
                break;
            end
        end
        if ~isempty(best_load)
            break;
        end
    end
    
    % 如果没有直接连接，创建连接（模拟开关操作）
    if ~isempty(best_load) && ~isempty(best_source)
        if adjacency_matrix(best_source, best_load) == 0
            adjacency_matrix(best_source, best_load) = 1;
            adjacency_matrix(best_load, best_source) = 1;
            switch_operations = [switch_operations; best_source, best_load];
        end
        visited(best_load) = true;
        unvisited_loads = setdiff(unvisited_loads, best_load);
    else
        % 如果无法连接，尝试通过其他节点
        break;
    end
end

end

