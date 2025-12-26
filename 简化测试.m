%% 简化测试 - 检查代码是否能基本运行
% 这个脚本只测试基本功能，不运行完整流程

clear; clc;

fprintf('========== 简化测试开始 ==========\n\n');

try
    % 测试1：生成支路数据
    fprintf('测试1: 生成支路数据...\n');
    num_nodes = 10;
    branch_data = generate_branch_data(num_nodes);
    fprintf('  ✓ 成功，生成 %d 条支路\n\n', size(branch_data, 1));
    
    % 测试2：生成负荷场景
    fprintf('测试2: 生成负荷场景...\n');
    num_load_nodes = 5;
    load_scenarios = generate_load_scenarios(num_load_nodes);
    fprintf('  ✓ 成功，生成 %d 个场景\n\n', length(load_scenarios));
    
    % 测试3：生成光伏场景
    fprintf('测试3: 生成光伏场景...\n');
    num_pv_nodes = 3;
    pv_scenarios = generate_pv_scenarios(num_pv_nodes);
    fprintf('  ✓ 成功，生成 %d 个场景\n\n', length(pv_scenarios));
    
    % 测试4：测试转供重构（简化）
    fprintf('测试4: 测试转供重构...\n');
    num_source_nodes = 1;
    P_load = load_scenarios{1}(:, 1);
    Q_load = load_scenarios{1}(:, 2);
    P_pv = pv_scenarios{1};
    
    [network_topology, reconfiguration_result] = network_reconfiguration(...
        branch_data, num_nodes, num_load_nodes, num_source_nodes, ...
        P_load, Q_load, P_pv);
    fprintf('  ✓ 转供重构完成\n\n');
    
    % 测试5：测试无功控制
    fprintf('测试5: 测试无功控制...\n');
    V_base = 12.66;
    [Q_control, reactive_control_result] = reactive_power_control(...
        network_topology, P_load, Q_load, P_pv, V_base);
    fprintf('  ✓ 无功控制完成\n\n');
    
    fprintf('========== 所有测试通过！==========\n');
    fprintf('代码应该可以正常运行。\n');
    fprintf('现在可以尝试运行 main_reproduction\n');
    
catch ME
    fprintf('\n========== 测试失败 ==========\n');
    fprintf('错误信息: %s\n', ME.message);
    fprintf('错误位置: %s (第 %d 行)\n', ME.stack(1).name, ME.stack(1).line);
    fprintf('\n请检查错误并修复后重试。\n');
end


