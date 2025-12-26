function plot_results(scenario_results, num_scenarios)
%% 绘制结果图
% 输入：
%   scenario_results - 场景结果结构体数组
%   num_scenarios - 场景数量

figure('Position', [100, 100, 1200, 800]);

% 子图1：各场景的承载能力对比
subplot(2, 2, 1);
hosting_capacities = zeros(num_scenarios, 1);
for i = 1:num_scenarios
    hosting_capacities(i) = scenario_results(i).hosting_capacity;
end
bar(hosting_capacities);
xlabel('场景');
ylabel('承载能力 (MW)');
title('各场景的分布式光伏承载能力');
grid on;
for i = 1:num_scenarios
    text(i, hosting_capacities(i), sprintf('%.2f', hosting_capacities(i)), ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
end

% 子图2：各场景的电压分布
subplot(2, 2, 2);
hold on;
colors = {'b', 'r', 'g', 'm'};
for i = 1:num_scenarios
    if isfield(scenario_results(i), 'voltage_profile')
        voltage = abs(scenario_results(i).voltage_profile);
        plot(1:length(voltage), voltage, 'Color', colors{i}, ...
            'LineWidth', 1.5, 'DisplayName', sprintf('场景%d', i));
    end
end
xlabel('节点编号');
ylabel('电压 (pu)');
title('各场景的电压分布');
legend('Location', 'best');
grid on;
yline(0.95, '--k', 'V_{min}');
yline(1.05, '--k', 'V_{max}');

% 子图3：各场景的最小/最大电压
subplot(2, 2, 3);
V_min_values = zeros(num_scenarios, 1);
V_max_values = zeros(num_scenarios, 1);
for i = 1:num_scenarios
    if isfield(scenario_results(i), 'power_flow')
        V_min_values(i) = scenario_results(i).power_flow.V_min;
        V_max_values(i) = scenario_results(i).power_flow.V_max;
    end
end
x = 1:num_scenarios;
plot(x, V_min_values, 'o-', 'LineWidth', 2, 'MarkerSize', 8, 'DisplayName', 'V_{min}');
hold on;
plot(x, V_max_values, 's-', 'LineWidth', 2, 'MarkerSize', 8, 'DisplayName', 'V_{max}');
xlabel('场景');
ylabel('电压 (pu)');
title('各场景的电压范围');
legend('Location', 'best');
grid on;
yline(0.95, '--k', 'V_{min}限值');
yline(1.05, '--k', 'V_{max}限值');

% 子图4：转供重构效果（开关操作次数）
subplot(2, 2, 4);
switch_operations = zeros(num_scenarios, 1);
for i = 1:num_scenarios
    if isfield(scenario_results(i), 'reconfiguration')
        switch_operations(i) = scenario_results(i).reconfiguration.num_switches;
    end
end
bar(switch_operations);
xlabel('场景');
ylabel('开关操作次数');
title('各场景的转供重构开关操作');
grid on;
for i = 1:num_scenarios
    text(i, switch_operations(i), sprintf('%d', switch_operations(i)), ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', 'bottom');
end

sgtitle('考虑转供重构和无功控制的分布式光伏承载能力提升策略 - 复现结果', ...
    'FontSize', 14, 'FontWeight', 'bold');

% 保存图片
saveas(gcf, 'reproduction_results.png');
fprintf('结果图已保存为: reproduction_results.png\n');

end


