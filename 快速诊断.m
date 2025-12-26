%% 快速诊断脚本
% 运行此脚本检查问题所在

fprintf('========== 快速诊断开始 ==========\n\n');

% 1. 检查MATLAB版本
fprintf('1. MATLAB版本: %s\n', version);
fprintf('   工作目录: %s\n\n', pwd);

% 2. 检查文件
fprintf('2. 检查文件是否存在:\n');
files = {'main_reproduction.m', 'generate_branch_data.m', 'generate_load_scenarios.m', ...
    'generate_pv_scenarios.m', 'network_reconfiguration.m', 'reactive_power_control.m', ...
    'power_flow_calculation.m', 'hosting_capacity_assessment.m', 'plot_results.m'};

for i = 1:length(files)
    if exist(files{i}, 'file')
        fprintf('   ✓ %s\n', files{i});
    else
        fprintf('   ✗ %s 缺失！\n', files{i});
    end
end
fprintf('\n');

% 3. 测试简单函数
fprintf('3. 测试函数:\n');
try
    test = generate_branch_data(5);
    fprintf('   ✓ generate_branch_data 正常\n');
catch ME
    fprintf('   ✗ generate_branch_data 错误: %s\n', ME.message);
end

try
    test = generate_load_scenarios(3);
    fprintf('   ✓ generate_load_scenarios 正常\n');
catch ME
    fprintf('   ✗ generate_load_scenarios 错误: %s\n', ME.message);
end

try
    test = generate_pv_scenarios(2);
    fprintf('   ✓ generate_pv_scenarios 正常\n');
catch ME
    fprintf('   ✗ generate_pv_scenarios 错误: %s\n', ME.message);
end

fprintf('\n========== 诊断完成 ==========\n');
fprintf('如果看到错误，请检查错误信息并修复\n');


