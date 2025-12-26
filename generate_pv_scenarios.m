function pv_scenarios = generate_pv_scenarios(num_pv_nodes)
%% 生成四种场景的光伏出力数据
% 输入：
%   num_pv_nodes - 光伏接入节点数量
% 输出：
%   pv_scenarios - 四种场景的光伏出力数据（cell数组）
%                 每个场景: P_pv (MW)

% 注意：这里生成示例数据，实际应从论文图4中直接读取四种场景的光伏出力数据
% 用户需要根据图4中的数据来替换这里的示例数据

pv_scenarios = cell(4, 1);

% 场景1：典型日光伏出力（示例数据）
% 实际应从图4场景1中读取
P_pv_1 = 0.3 + 0.4*rand(num_pv_nodes, 1);  % 光伏出力 (MW)
pv_scenarios{1} = P_pv_1;

% 场景2：高光伏出力场景（示例数据）
% 实际应从图4场景2中读取
P_pv_2 = 0.6 + 0.5*rand(num_pv_nodes, 1);  % 光伏出力 (MW)
pv_scenarios{2} = P_pv_2;

% 场景3：低光伏出力场景（示例数据）
% 实际应从图4场景3中读取
P_pv_3 = 0.1 + 0.2*rand(num_pv_nodes, 1);  % 光伏出力 (MW)
pv_scenarios{3} = P_pv_3;

% 场景4：特殊场景（示例数据）
% 实际应从图4场景4中读取
P_pv_4 = 0.4 + 0.3*rand(num_pv_nodes, 1);  % 光伏出力 (MW)
pv_scenarios{4} = P_pv_4;

% ========== 重要提示 ==========
% 请根据论文图4中的实际数据，替换上述示例数据
% 建议的读取方式：
% 1. 从PDF中提取图4的数据
% 2. 或者手动输入图4中显示的光伏出力值
% 3. 数据格式：每个场景的光伏出力应为列向量 P_pv
% =============================

end


