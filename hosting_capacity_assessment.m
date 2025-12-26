function [hosting_capacity, result] = hosting_capacity_assessment(...
    voltage_profile, power_flow_result, network_topology)
%% 分布式光伏承载能力评估
% 功能：评估配电网的分布式光伏承载能力
% 
% 输入：
%   voltage_profile - 电压分布
%   power_flow_result - 潮流计算结果
%   network_topology - 网络拓扑
% 
% 输出：
%   hosting_capacity - 承载能力 (MW)
%   result - 评估结果

fprintf('  评估分布式光伏承载能力...\n');

% 电压约束
V_min_limit = 0.95;  % 最小电压限值 (pu)
V_max_limit = 1.05;  % 最大电压限值 (pu)

% 检查电压是否在允许范围内
V_min = min(abs(voltage_profile));
V_max = max(abs(voltage_profile));

voltage_violation = (V_min < V_min_limit) || (V_max > V_max_limit);

% 计算当前光伏总容量
pv_nodes = network_topology.pv_nodes;
current_pv_capacity = 0;
if isfield(power_flow_result, 'P_node')
    for i = 1:length(pv_nodes)
        if pv_nodes(i) <= length(power_flow_result.P_node)
            if power_flow_result.P_node(pv_nodes(i)) < 0  % 负值表示注入
                current_pv_capacity = current_pv_capacity + ...
                    abs(power_flow_result.P_node(pv_nodes(i)));
            end
        end
    end
end

% 承载能力评估
% 如果电压在允许范围内，承载能力为当前光伏容量
% 如果电压越限，需要减少光伏容量

if ~voltage_violation
    hosting_capacity = current_pv_capacity;
    capacity_status = '满足约束';
else
    % 如果电压越限，估算可承载的光伏容量
    if V_max > V_max_limit
        % 电压偏高，需要减少光伏容量
        voltage_margin = V_max_limit - V_max;
        reduction_factor = max(0, 1 + voltage_margin * 2);  % 简化估算
        hosting_capacity = current_pv_capacity * reduction_factor;
    else
        % 电压偏低，可能不是光伏导致的
        hosting_capacity = current_pv_capacity;
    end
    capacity_status = '电压越限';
end

% 保存结果
result = struct();
result.hosting_capacity = hosting_capacity;
result.current_pv_capacity = current_pv_capacity;
result.voltage_violation = voltage_violation;
result.V_min = V_min;
result.V_max = V_max;
result.V_min_limit = V_min_limit;
result.V_max_limit = V_max_limit;
result.capacity_status = capacity_status;

fprintf('  承载能力评估完成: %.2f MW (%s)\n', hosting_capacity, capacity_status);

end


