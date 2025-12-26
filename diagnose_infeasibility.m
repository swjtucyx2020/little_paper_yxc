function diagnose_infeasibility(branch_data, source_buses, P_L_nom, Q_L_nom, P_PV_nom, S_DPV_base)
%% 诊断主问题不可行的可能原因

fprintf('\n========== 不可行性诊断 ==========\n');

[num_buses, T, num_scen] = size(P_L_nom);
num_br = size(branch_data, 1);

% 1. 检查数据是否有 NaN/Inf
fprintf('1. 数据完整性检查：\n');
if any(isnan(P_L_nom(:))) || any(isinf(P_L_nom(:)))
    fprintf('   ✗ P_L_nom 包含 NaN 或 Inf\n');
else
    fprintf('   ✓ P_L_nom 正常\n');
end

if any(isnan(Q_L_nom(:))) || any(isinf(Q_L_nom(:)))
    fprintf('   ✗ Q_L_nom 包含 NaN 或 Inf\n');
else
    fprintf('   ✓ Q_L_nom 正常\n');
end

if any(isnan(P_PV_nom(:))) || any(isinf(P_PV_nom(:)))
    fprintf('   ✗ P_PV_nom 包含 NaN 或 Inf\n');
else
    fprintf('   ✓ P_PV_nom 正常\n');
end

% 2. 检查功率平衡（粗略）
fprintf('\n2. 功率平衡粗略检查（场景1，时段1）：\n');
s = 1; t = 1;
total_load = sum(P_L_nom(:, t, s));
total_pv_nom = sum(P_PV_nom(:, t, s));
fprintf('   总负荷: %.2f MW\n', total_load);
fprintf('   总光伏名义值: %.2f MW\n', total_pv_nom);
fprintf('   净负荷: %.2f MW\n', total_load - total_pv_nom);

if total_load - total_pv_nom < 0
    fprintf('   ⚠ 净负荷为负，可能需要从电网注入功率\n');
end

% 3. 检查源节点
fprintf('\n3. 源节点检查：\n');
fprintf('   源节点: %s\n', mat2str(source_buses));
for k = 1:numel(source_buses)
    src = source_buses(k);
    if src > num_buses
        fprintf('   ✗ 源节点 %d 超出节点范围 [1, %d]\n', src, num_buses);
    else
        fprintf('   ✓ 源节点 %d 有效\n', src);
    end
end

% 4. 检查网络连通性
fprintf('\n4. 网络连通性检查：\n');
from_bus = branch_data(:, 1);
to_bus = branch_data(:, 2);
all_nodes_in_branches = unique([from_bus; to_bus]);
if length(all_nodes_in_branches) ~= num_buses
    fprintf('   ⚠ 网络可能不连通：分支涉及 %d 个节点，但总节点数为 %d\n', ...
        length(all_nodes_in_branches), num_buses);
    missing = setdiff(1:num_buses, all_nodes_in_branches);
    if ~isempty(missing)
        fprintf('   缺失节点: %s\n', mat2str(missing(1:min(10, length(missing)))));
    end
else
    fprintf('   ✓ 网络连通性正常\n');
end

% 5. 检查光伏装机
fprintf('\n5. 光伏装机检查：\n');
total_pv_capacity = sum(S_DPV_base);
fprintf('   总光伏装机: %.2f MW\n', total_pv_capacity);
pv_nodes = find(S_DPV_base > 0);
fprintf('   光伏节点数: %d\n', length(pv_nodes));
if isempty(pv_nodes)
    fprintf('   ⚠ 没有光伏节点，可能导致目标函数为 0\n');
end

% 6. 检查约束可能过严的情况
fprintf('\n6. 约束合理性检查：\n');
Vmin = 0.95; Vmax = 1.05;
fprintf('   电压范围: [%.2f, %.2f] pu\n', Vmin, Vmax);
S_line_max = 0.5;
fprintf('   线流上限: %.2f pu\n', S_line_max);

% 估算最大可能功率流（非常粗略）
max_power_per_branch = S_line_max * 10;  % 假设 S_base = 10 MVA
fprintf('   单条支路最大功率流: %.2f MW\n', max_power_per_branch);
fprintf('   总支路数: %d\n', num_br);
fprintf('   理论最大传输能力: %.2f MW\n', max_power_per_branch * num_br);

if total_load > max_power_per_branch * num_br * 0.5
    fprintf('   ⚠ 总负荷可能接近网络传输能力上限\n');
end

fprintf('==================================\n\n');

end

