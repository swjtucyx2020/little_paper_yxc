%% 从图4中读取四种场景的数据
% 使用方法：
% 1. 打开论文PDF，找到图4
% 2. 读取四种场景的负荷和光伏数据
% 3. 将数据填入下面的矩阵中
% 4. 运行此文件，数据将保存到工作空间

%% ========== 场景1数据 ==========
% 从图4场景1中读取负荷数据
% 格式：[节点编号, 有功负荷P(MW), 无功负荷Q(MVar)]
% 示例（请替换为实际数据）：
scenario1_load = [
    2, 0.5, 0.15;
    3, 0.6, 0.18;
    4, 0.4, 0.12;
    % ... 继续添加其他负荷节点的数据
];

% 从图4场景1中读取光伏出力数据
% 格式：[节点编号, 光伏出力P(MW)]
% 示例（请替换为实际数据）：
scenario1_pv = [
    15, 0.3;
    18, 0.4;
    22, 0.35;
    % ... 继续添加其他光伏节点的数据
];

%% ========== 场景2数据 ==========
% 从图4场景2中读取负荷数据
scenario2_load = [
    2, 0.8, 0.24;
    3, 0.9, 0.27;
    4, 0.7, 0.21;
    % ... 继续添加其他负荷节点的数据
];

% 从图4场景2中读取光伏出力数据
scenario2_pv = [
    15, 0.6;
    18, 0.7;
    22, 0.65;
    % ... 继续添加其他光伏节点的数据
];

%% ========== 场景3数据 ==========
% 从图4场景3中读取负荷数据
scenario3_load = [
    2, 0.2, 0.06;
    3, 0.25, 0.075;
    4, 0.15, 0.045;
    % ... 继续添加其他负荷节点的数据
];

% 从图4场景3中读取光伏出力数据
scenario3_pv = [
    15, 0.1;
    18, 0.15;
    22, 0.12;
    % ... 继续添加其他光伏节点的数据
];

%% ========== 场景4数据 ==========
% 从图4场景4中读取负荷数据
scenario4_load = [
    2, 0.4, 0.12;
    3, 0.5, 0.15;
    4, 0.35, 0.105;
    % ... 继续添加其他负荷节点的数据
];

% 从图4场景4中读取光伏出力数据
scenario4_pv = [
    15, 0.4;
    18, 0.45;
    22, 0.4;
    % ... 继续添加其他光伏节点的数据
];

%% ========== 数据转换 ==========
% 将数据转换为代码需要的格式

% 提取负荷数据（按节点顺序）
num_load_nodes = max([scenario1_load(:,1); scenario2_load(:,1); ...
    scenario3_load(:,1); scenario4_load(:,1)]) - 1;  % 假设节点1是电源

load_scenarios = cell(4, 1);
load_scenarios{1} = extract_load_data(scenario1_load, num_load_nodes);
load_scenarios{2} = extract_load_data(scenario2_load, num_load_nodes);
load_scenarios{3} = extract_load_data(scenario3_load, num_load_nodes);
load_scenarios{4} = extract_load_data(scenario4_load, num_load_nodes);

% 提取光伏数据（按节点顺序）
num_pv_nodes = max([scenario1_pv(:,1); scenario2_pv(:,1); ...
    scenario3_pv(:,1); scenario4_pv(:,1)]) - num_load_nodes - 1;

pv_scenarios = cell(4, 1);
pv_scenarios{1} = extract_pv_data(scenario1_pv, num_pv_nodes);
pv_scenarios{2} = extract_pv_data(scenario2_pv, num_pv_nodes);
pv_scenarios{3} = extract_pv_data(scenario3_pv, num_pv_nodes);
pv_scenarios{4} = extract_pv_data(scenario4_pv, num_pv_nodes);

fprintf('数据已从图4读取并转换完成！\n');
fprintf('负荷节点数: %d\n', num_load_nodes);
fprintf('光伏节点数: %d\n', num_pv_nodes);

% 保存到工作空间
assignin('base', 'load_scenarios', load_scenarios);
assignin('base', 'pv_scenarios', pv_scenarios);

%% 辅助函数
function load_data = extract_load_data(scenario_load, num_nodes)
    % 从场景数据中提取负荷数据
    load_data = zeros(num_nodes, 2);
    for i = 1:size(scenario_load, 1)
        node_idx = scenario_load(i, 1) - 1;  % 假设节点1是电源
        if node_idx > 0 && node_idx <= num_nodes
            load_data(node_idx, 1) = scenario_load(i, 2);  % P
            load_data(node_idx, 2) = scenario_load(i, 3);  % Q
        end
    end
end

function pv_data = extract_pv_data(scenario_pv, num_nodes)
    % 从场景数据中提取光伏数据
    pv_data = zeros(num_nodes, 1);
    for i = 1:size(scenario_pv, 1)
        node_idx = scenario_pv(i, 1) - num_nodes - 1;  % 调整索引
        if node_idx > 0 && node_idx <= num_nodes
            pv_data(node_idx) = scenario_pv(i, 2);  % P
        end
    end
end


