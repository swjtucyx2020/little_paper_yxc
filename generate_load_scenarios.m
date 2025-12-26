function load_scenarios = generate_load_scenarios(num_load_nodes)
%% 生成四种场景的负荷数据
% 输入：
%   num_load_nodes - 负荷节点数量
% 输出：
%   load_scenarios - 四种场景的负荷数据（cell数组）
%                   每个场景: [P_load, Q_load] (MW, MVar)

% 注意：这里生成示例数据，实际应从论文图4中直接读取四种场景的负荷数据
% 用户需要根据图4中的数据来替换这里的示例数据

load_scenarios = cell(4, 1);

% 场景1：典型日负荷（示例数据）
% 实际应从图4场景1中读取
P_load_1 = 0.5 + 0.5*rand(num_load_nodes, 1);  % 有功负荷 (MW)
Q_load_1 = 0.3*P_load_1;  % 无功负荷 (MVar)，功率因数约0.95
load_scenarios{1} = [P_load_1, Q_load_1];

% 场景2：高负荷场景（示例数据）
% 实际应从图4场景2中读取
P_load_2 = 0.8 + 0.7*rand(num_load_nodes, 1);  % 有功负荷 (MW)
Q_load_2 = 0.3*P_load_2;  % 无功负荷 (MVar)
load_scenarios{2} = [P_load_2, Q_load_2];

% 场景3：低负荷场景（示例数据）
% 实际应从图4场景3中读取
P_load_3 = 0.2 + 0.3*rand(num_load_nodes, 1);  % 有功负荷 (MW)
Q_load_3 = 0.3*P_load_3;  % 无功负荷 (MVar)
load_scenarios{3} = [P_load_3, Q_load_3];

% 场景4：特殊场景（示例数据）
% 实际应从图4场景4中读取
P_load_4 = 0.4 + 0.6*rand(num_load_nodes, 1);  % 有功负荷 (MW)
Q_load_4 = 0.3*P_load_4;  % 无功负荷 (MVar)
load_scenarios{4} = [P_load_4, Q_load_4];

% ========== 重要提示 ==========
% 请根据论文图4中的实际数据，替换上述示例数据
% 建议的读取方式：
% 1. 从PDF中提取图4的数据
% 2. 或者手动输入图4中显示的负荷值
% 3. 数据格式：每个场景的负荷数据应为 [P_load, Q_load] 矩阵
% =============================

end


