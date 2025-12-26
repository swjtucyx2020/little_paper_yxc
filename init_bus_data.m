function [P_L_base, Q_L_base, S_DPV_base, load_buses, pv_buses] = init_bus_data(num_buses, source_buses)
%% 初始化各节点的基准负荷和光伏装机（可根据论文或工程经验修改）
% 输出：
%   P_L_base    - num_buses×1，各节点基准有功负荷 (MW)
%   Q_L_base    - num_buses×1，各节点基准无功负荷 (MVar)
%   S_DPV_base  - num_buses×1，各节点光伏装机容量 (MW)
%   load_buses  - 负荷节点集合（索引）
%   pv_buses    - 光伏接入节点集合（索引）
%
% 说明：
% - P_L_base, Q_L_base 用于按时间曲线和场景放大：
%     P_L(i,t,s) = P_L_base(i) * load_profile(s,t)
% - S_DPV_base 用于按时间曲线得到光伏出力：
%     P_DPV_nom(i,t,s) = S_DPV_base(i) * pv_profile(s,t)
% - 本文件给出的是一个“合理的示例分布”，请按论文中的 99 节点系统
%   或你自己的算例数据进行修改。

P_L_base   = zeros(num_buses, 1);
Q_L_base   = zeros(num_buses, 1);
S_DPV_base = zeros(num_buses, 1);

all_buses = (1:num_buses).';

% 负荷节点：除电源节点以外的所有节点
load_buses = setdiff(all_buses, source_buses(:));

% 光伏接入节点：示例选择每段馈线中部的若干节点
pv_buses = [...
    3; 6; 9; 16; 20; 27; 40; ...  % 第一段 1~33
    43; 45; 51; 58; 69; 74; ...  % 第二段 34~66
    83; 90; 93       % 第三段 67~99
];

pv_buses = pv_buses(pv_buses <= num_buses);  % 防止越界

% === 基准负荷示例（总负荷约 20 MW / 99 节点，功率因数约 0.95） ===
% 可以按每段馈线分配不同规模的负荷

% 每个负荷节点分配约 1200 kW 作为基准，再按馈线位置微调
P_per_load = 1500;  % kW
for k = 1:numel(load_buses)
    i = load_buses(k);
    % 简单按节点编号做一个递增，增加一点空间差异
    scale = 0.85 + 0.3 * (i / num_buses);  % 0.85~1.15，使平均约1500kW
    P_L_base(i) = P_per_load * scale;
end

% 无功负荷：假设功率因数 cosφ ≈ 0.95（滞后）
pf = 0.95;
Q_L_base = P_L_base .* tan(acos(pf));

% === 光伏装机示例（总装机约 12800 kW，集中在 pv_buses） ===
% 每个光伏节点约 600 kW（更合理的分布式光伏容量）
S_per_pv = 600;  % kW，每个光伏节点的装机容量
if ~isempty(pv_buses)
    % 可以给不同节点设置不同的光伏容量（在500-700kW范围内变化）
    for k = 1:numel(pv_buses)
        i = pv_buses(k);
        scale_pv = 0.83 + 0.34 * (k / numel(pv_buses));  % 0.83~1.17，使平均约600kW
        S_DPV_base(i) = S_per_pv * scale_pv;
    end
end

% === 重要提示 ===
% 1）请根据论文中 99 节点系统的节点负荷 / 光伏配置修改上述分配逻辑；
% 2）如果你有精确的节点数据，可以直接在此处给出每个节点的 P_L_base、
%    Q_L_base 和 S_DPV_base 数值表；
% 3）如果部分节点同时有负荷和光伏，这里的设置已经支持（不冲突）。

% === 额外检查：确保孤立节点（未连接在网络中的节点）没有负荷和光伏 ===
% 这样可以避免模型不可行（有负荷但无法供电）
try
    [branch_data_check, ~, ~, ~] = build_99bus_network();
    from_bus = branch_data_check(:,1);
    to_bus   = branch_data_check(:,2);
    all_nodes_in_branches = unique([from_bus; to_bus]);
    
    isolated_nodes = setdiff((1:num_buses).', all_nodes_in_branches);
    
    if ~isempty(isolated_nodes)
        fprintf('警告：检测到 %d 个孤立节点（未连接在网络中）：%s\n', ...
            length(isolated_nodes), mat2str(isolated_nodes));
        fprintf('  将这些节点的负荷和光伏装机清零，以避免模型不可行。\n');
        
        % 将孤立节点的负荷和光伏装机全部清零
        P_L_base(isolated_nodes)   = 0;
        Q_L_base(isolated_nodes)   = 0;
        S_DPV_base(isolated_nodes) = 0;
        
        % 从负荷节点集合中移除孤立节点
        load_buses = setdiff(load_buses, isolated_nodes);
    end
catch ME
    % 如果 build_99bus_network 调用失败，跳过此检查
    warning('无法检查孤立节点：%s', ME.message);
end

end


