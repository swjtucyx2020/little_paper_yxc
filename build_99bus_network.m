function [branch_data, source_buses, num_buses, region_nodes, upstream, dnstream] = build_99bus_network()
%% 构建论文所用的 99 节点网络拓扑（3 个供电区域，各自独立）
% 输出：
%   branch_data  - 支路数据矩阵 [from, to, R(pu), X(pu)]
%   source_buses - 电源节点编号（99, 31, 64）对应三个区域的电源节点
%   num_buses    - 总节点数（99）
%   region_nodes - 三个区域的节点集合（cell数组，3×1）
%
% 说明：
% - 99 个节点划分为 3 个独立供电区域，三个区域之间没有互济
% - 区域1：电源节点 99，包含节点 1-17, 32-35, 36-38, 39-46, 99
% - 区域2：电源节点 31，包含节点 18-31, 80-91, 92-94, 95-98
% - 区域3：电源节点 64，包含节点 47-64, 65-72, 73-75, 76-79
% - 每个区域独立满足潮流约束，优化各自区域内的光伏消纳

num_buses = 99;
source_buses = [99, 31, 64];  % 三个供电区域的电源节点（按区域顺序）

% 定义三个区域的节点集合
% 区域1：电源节点 99
region1_nodes = unique([99, 1:17, 32:35, 36:38, 39:46]);
% 区域2：电源节点 31
region2_nodes = unique([18:31, 80:91, 92:94, 95:98]);
% 区域3：电源节点 64
region3_nodes = unique([47:64, 65:72, 73:75, 76:79]);

region_nodes = {region1_nodes, region2_nodes, region3_nodes};

% 每段馈线的节点范围（按三个区域组织）
% 注意：MATLAB 中降序序列需要使用 -1 步长，例如 31:-1:26 而不是 31:26
feeders = {
    % 区域1 (电源节点: 99)
    [99,1:17],              % 馈线1：从99到1-17
    [2, 36:38],             % 馈线1-2：从2到36-38
    [5, 39:46],             % 馈线1-3：从5到39-46
    [1, 32:35],             % 馈线1-6：从1到32-35
    
    % 区域2 (电源节点: 31)
    [31:-1:26, 80:91],      % 馈线2-1：从31到30到29...到26，然后26到80-91
    [26:-1:18],             % 馈线2-2：从26到25到24...到18
    [29,92:94],             % 馈线2-3：从29到92-94
    [30, 95:98],            % 馈线2-4：从30到95-98
    
    % 区域3 (电源节点: 64)
    [64:-1:47],             % 馈线3-1：从64到63到62...到47
    [63,76:79],             % 馈线3-2：从63到76-79
    [62, 73:75],            % 馈线3-3：从62到73-75
    [59,65:72]              % 馈线3-6：从59到65-72
};

% 典型配网标幺阻抗（以 12.66 kV / 10 MVA 为基准的近似值）
R_pu = 0.001;   % 每段线路的电阻标幺值（可根据需要修改为向量）
X_pu = 0.003;   % 每段线路的电抗标幺值

branch_list = [];

% 构建支路：遍历每个馈线，按顺序连接节点
% 注意：MATLAB 会自动展开 [31:-1:26, 80:91] 为 [31, 30, 29, 28, 27, 26, 80, 81, ..., 91]
for f = 1:numel(feeders)
    % 获取当前馈线的节点序列
    nodes_raw = feeders{f};
    
    % 确保 nodes 是行向量（统一格式）
    if size(nodes_raw, 1) > size(nodes_raw, 2)
        nodes = nodes_raw.';
    else
        nodes = nodes_raw;
    end
    
    % 调试输出：显示展开后的节点序列（仅对长序列的馈线）
    if length(nodes) > 10
        fprintf('馈线 %d: 节点序列长度 = %d，前5个节点 = %s，后5个节点 = %s\n', ...
            f, length(nodes), ...
            mat2str(nodes(1:min(5, length(nodes)))), ...
            mat2str(nodes(max(1, length(nodes)-4):length(nodes))));
    end
    
    % 按顺序连接节点：n1-n2, n2-n3, ..., n_{m-1}-n_m
    num_nodes_in_feeder = length(nodes);
    
    for k = 1:(num_nodes_in_feeder - 1)
        from_bus = nodes(k);
        to_bus   = nodes(k + 1);
        
        
        % 添加支路
        branch_list = [branch_list;
            from_bus, to_bus, R_pu, X_pu];
    end
end

branch_data = branch_list;

% 验证：检查所有节点是否都被连接
all_nodes_in_branches = unique([branch_data(:,1); branch_data(:,2)]);
missing_nodes = setdiff(1:num_buses, all_nodes_in_branches);
if ~isempty(missing_nodes)
    warning('以下节点未出现在任何支路中：%s', mat2str(missing_nodes));
    fprintf('  这些节点将无法从电源节点获得供电，可能导致模型不可行。\n');
    fprintf('  请检查 feeders 定义，确保所有节点都被正确连接。\n');
end

%% 构建 upstream 和 dnstream 矩阵（用于潮流约束）
% upstream(i,j) = 1 表示节点 i 是支路 j 的末端节点（下游节点，功率流入节点 i）
% dnstream(i,j) = 1 表示节点 i 是支路 j 的首端节点（上游节点，功率从节点 i 流出）
num_br = size(branch_data, 1);
upstream = zeros(num_buses, num_br);  % 末端节点矩阵
dnstream = zeros(num_buses, num_br);  % 首端节点矩阵

for l = 1:num_br
    from_node = branch_data(l, 1);  % 支路 l 的首端节点（上游）
    to_node   = branch_data(l, 2);  % 支路 l 的末端节点（下游）
    
    upstream(from_node, l) = 1;  % 从节点 from_node 流出
    dnstream(to_node, l)   = 1;  % 流入节点 to_node
end

% === 重要提示 ===
% 1）如果论文中给出了更精细的 99 节点拓扑（例如某些支路不在简单链上，
%    或存在联络线），请在此处直接修改 branch_list。
% 2）如果你使用的是 IEEE 33 节点系统三份拼接，可直接用其单馈线参数填充
%    每一段 feeders{f} 的支路参数。
% 3）upstream 和 dnstream 矩阵用于在 solve_master_problem.m 中定义功率平衡约束

end


