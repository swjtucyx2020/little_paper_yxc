function branch_data = generate_branch_data(num_nodes)
%% 生成支路数据
% 输入：
%   num_nodes - 节点数量
% 输出：
%   branch_data - 支路数据矩阵 [起始节点, 终止节点, R(ohm/km), X(ohm/km), 长度(km)]

% 注意：这里生成示例数据，实际应从论文中获取真实的支路阻抗参数
% 典型的配电网支路参数范围：
% R: 0.1-0.5 ohm/km
% X: 0.1-0.4 ohm/km
% 长度: 0.5-5 km

branch_data = zeros(num_nodes-1, 5);

% 假设为辐射状网络结构（典型的配电网结构）
for i = 1:num_nodes-1
    branch_data(i, 1) = i;  % 起始节点
    branch_data(i, 2) = i + 1;  % 终止节点
    
    % 随机生成合理的支路参数（实际应从论文中获取）
    branch_data(i, 3) = 0.2 + 0.3*rand();  % 电阻 (ohm/km)
    branch_data(i, 4) = 0.15 + 0.25*rand();  % 电抗 (ohm/km)
    branch_data(i, 5) = 0.5 + 4.5*rand();  % 长度 (km)
end

% 注意：实际使用时，应该根据论文中的具体网络拓扑和支路参数来设置
% 例如，如果是IEEE 33节点系统或其他标准测试系统，应使用相应的标准参数

end


