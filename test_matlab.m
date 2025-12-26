%% 测试MATLAB环境
% 这个脚本用于检查MATLAB是否正常工作

fprintf('========== MATLAB环境测试 ==========\n\n');

% 测试1：检查MATLAB版本
fprintf('1. MATLAB版本信息：\n');
try
    version_info = version;
    fprintf('   MATLAB版本: %s\n', version_info);
    fprintf('   ✓ MATLAB已安装\n\n');
catch
    fprintf('   ✗ 无法获取MATLAB版本信息\n\n');
end

% 测试2：检查基本功能
fprintf('2. 基本功能测试：\n');
try
    test_array = [1, 2, 3, 4, 5];
    result = sum(test_array);
    fprintf('   数组求和测试: sum([1,2,3,4,5]) = %d\n', result);
    fprintf('   ✓ 基本功能正常\n\n');
catch ME
    fprintf('   ✗ 基本功能测试失败: %s\n\n', ME.message);
end

% 测试3：检查文件是否存在
fprintf('3. 检查必要的函数文件：\n');
required_files = {
    'generate_branch_data.m',
    'generate_load_scenarios.m',
    'generate_pv_scenarios.m',
    'network_reconfiguration.m',
    'reactive_power_control.m',
    'power_flow_calculation.m',
    'hosting_capacity_assessment.m',
    'plot_results.m'
};

all_exist = true;
for i = 1:length(required_files)
    if exist(required_files{i}, 'file')
        fprintf('   ✓ %s 存在\n', required_files{i});
    else
        fprintf('   ✗ %s 不存在\n', required_files{i});
        all_exist = false;
    end
end

if all_exist
    fprintf('   ✓ 所有必要文件都存在\n\n');
else
    fprintf('   ✗ 部分文件缺失\n\n');
end

% 测试4：测试函数调用
fprintf('4. 测试函数调用：\n');
try
    test_nodes = 5;
    branch_data = generate_branch_data(test_nodes);
    fprintf('   generate_branch_data 测试: 成功生成 %d 条支路数据\n', size(branch_data, 1));
    
    test_load_nodes = 3;
    load_scenarios = generate_load_scenarios(test_load_nodes);
    fprintf('   generate_load_scenarios 测试: 成功生成 %d 个场景\n', length(load_scenarios));
    
    test_pv_nodes = 2;
    pv_scenarios = generate_pv_scenarios(test_pv_nodes);
    fprintf('   generate_pv_scenarios 测试: 成功生成 %d 个场景\n', length(pv_scenarios));
    
    fprintf('   ✓ 函数调用测试通过\n\n');
catch ME
    fprintf('   ✗ 函数调用测试失败: %s\n', ME.message);
    fprintf('   错误位置: %s (第 %d 行)\n\n', ME.stack(1).file, ME.stack(1).line);
end

% 测试5：检查当前工作目录
fprintf('5. 当前工作目录：\n');
fprintf('   %s\n\n', pwd);

fprintf('========== 测试完成 ==========\n');
fprintf('\n如果看到错误信息，请检查：\n');
fprintf('1. 是否安装了MATLAB\n');
fprintf('2. 所有.m文件是否在同一目录下\n');
fprintf('3. 当前工作目录是否正确\n');


