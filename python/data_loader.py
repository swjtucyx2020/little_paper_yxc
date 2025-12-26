"""
数据加载模块
负责加载99节点系统数据和四种场景的负荷、光伏数据
"""

import numpy as np
import pandas as pd
from typing import Dict, List
import json


def load_99bus_data() -> Dict:
    """
    加载99节点系统数据
    
    注意：由于论文中没有给出具体的支路阻抗等参数，
    这里使用合理的默认值。实际使用时需要根据实际情况调整。
    
    Returns:
    --------
    Dict
        99节点系统数据
    """
    num_nodes = 99
    
    # 节点类型定义（需要根据实际情况调整）
    # 假设前10个节点为电源节点
    source_nodes = list(range(1, 11))
    
    # 假设节点11-99为负荷节点
    load_nodes = list(range(11, num_nodes + 1))
    
    # 假设部分节点接有DPV（需要根据实际情况调整）
    # 这里假设节点20-40接有DPV
    DPV_nodes = list(range(20, 41))
    
    # 支路数据（需要根据实际情况调整）
    # 这里使用合理的默认值
    branches = []
    for i in range(1, num_nodes):
        branches.append({
            'from': i,
            'to': i + 1,
            'resistance': 0.1 + np.random.rand() * 0.1,  # 电阻 (ohm)
            'reactance': 0.15 + np.random.rand() * 0.1,  # 电抗 (ohm)
            'max_current': 500,  # 最大电流 (A)
        })
    
    # DPV容量（kVA）
    DPV_capacity = {}
    for node in DPV_nodes:
        DPV_capacity[node] = 500 + np.random.rand() * 500  # 500-1000 kVA
    
    # 无功补偿设备位置（需要根据实际情况调整）
    CB_nodes = [15, 25, 35, 45, 55, 65, 75, 85, 95]  # 电容器组节点
    SVC_nodes = [30, 50, 70, 90]  # SVC节点
    
    # 变压器数据（需要根据实际情况调整）
    transformers = []
    for i in range(1, 10):
        transformers.append({
            'node': i * 10,
            'min_tap': -5,
            'max_tap': 5,
            'tap_step': 0.625,  # 档位步长
            'rated_voltage': 10.0  # 额定电压 (kV)
        })
    
    # 转供开关数据（需要根据实际情况调整）
    # 假设有20个转供开关
    switches = []
    for i in range(1, 21):
        switches.append({
            'id': i,
            'from': np.random.randint(1, num_nodes + 1),
            'to': np.random.randint(1, num_nodes + 1),
            'type': 'tie'  # 联络开关
        })
    
    network_data = {
        'num_nodes': num_nodes,
        'num_branches': len(branches),
        'source_nodes': source_nodes,
        'load_nodes': load_nodes,
        'DPV_nodes': DPV_nodes,
        'branches': branches,
        'DPV_capacity': DPV_capacity,
        'CB_nodes': CB_nodes,
        'SVC_nodes': SVC_nodes,
        'CB_capacity': 1000,  # kvar
        'SVC_capacity': 2000,  # kvar
        'transformers': transformers,
        'num_transformers': len(transformers),
        'switches': switches,
        'num_switches': len(switches),
        'base_voltage': 10.0,  # kV
        'base_power': 1000,  # kVA
    }
    
    return network_data


def load_scenario_data() -> List[Dict]:
    """
    加载四种场景的负荷和光伏数据
    
    注意：由于无法直接从PDF中读取图4的数据，
    这里创建了数据框架。实际使用时需要手动输入图4中的数据。
    
    数据格式说明：
    - 每个场景包含多个时段（例如24小时）
    - 每个节点在每个时段有负荷值和光伏最大出力值
    - 需要从论文图4中读取具体数值
    
    Returns:
    --------
    List[Dict]
        四种场景的数据列表
    """
    # 尝试从文件加载
    try:
        with open('scenario_data_template.json', 'r', encoding='utf-8') as f:
            data = json.load(f)
            scenarios = data.get('scenarios', [])
            if scenarios:
                print("   从 scenario_data_template.json 加载场景数据")
                return scenarios
    except FileNotFoundError:
        pass
    
    # 如果文件不存在，生成示例数据
    num_periods = 24  # 24小时
    num_nodes = 99
    
    scenarios = []
    
    # 场景1：典型日场景（需要从图4读取）
    scenario1 = {
        'id': 1,
        'name': '典型日场景',
        'num_periods': num_periods,
        'load': {},  # {node: [load_t1, load_t2, ..., load_t24]}
        'DPV_max': {},  # {node: [pv_max_t1, pv_max_t2, ..., pv_max_t24]}
        'probability': 0.25  # 场景概率
    }
    
    # 场景2：高负荷场景（需要从图4读取）
    scenario2 = {
        'id': 2,
        'name': '高负荷场景',
        'num_periods': num_periods,
        'load': {},
        'DPV_max': {},
        'probability': 0.25
    }
    
    # 场景3：高光伏场景（需要从图4读取）
    scenario3 = {
        'id': 3,
        'name': '高光伏场景',
        'num_periods': num_periods,
        'load': {},
        'DPV_max': {},
        'probability': 0.25
    }
    
    # 场景4：极端场景（需要从图4读取）
    scenario4 = {
        'id': 4,
        'name': '极端场景',
        'num_periods': num_periods,
        'load': {},
        'DPV_max': {},
        'probability': 0.25
    }
    
    # 生成示例数据（实际需要从图4读取）
    # 这里使用合理的默认值作为示例
    load_nodes = list(range(11, 100))
    DPV_nodes = list(range(20, 41))
    
    for scenario in [scenario1, scenario2, scenario3, scenario4]:
        # 生成负荷数据
        for node in load_nodes:
            # 典型日负荷曲线（需要从图4读取）
            base_load = 100 + np.random.rand() * 200  # 基础负荷 (kW)
            load_profile = []
            for t in range(num_periods):
                # 模拟日负荷曲线（实际需要从图4读取）
                if 6 <= t <= 22:  # 白天
                    load = base_load * (0.8 + 0.4 * np.sin((t - 6) * np.pi / 16))
                else:  # 夜间
                    load = base_load * 0.5
                
                # 根据场景调整
                if scenario['name'] == '高负荷场景':
                    load *= 1.3
                elif scenario['name'] == '极端场景':
                    load *= 1.5 if t < 12 else 0.8
                
                load_profile.append(load)
            scenario['load'][str(node)] = load_profile
        
        # 生成光伏最大出力数据
        for node in DPV_nodes:
            # 典型日光伏曲线（需要从图4读取）
            pv_max_profile = []
            for t in range(num_periods):
                # 模拟光伏出力曲线（实际需要从图4读取）
                if 6 <= t <= 18:  # 白天有光照
                    pv_max = 500 * np.sin((t - 6) * np.pi / 12) ** 2
                else:  # 夜间无光照
                    pv_max = 0
                
                # 根据场景调整
                if scenario['name'] == '高光伏场景':
                    pv_max *= 1.2
                elif scenario['name'] == '极端场景':
                    pv_max *= 0.7 if t < 12 else 1.3
                
                pv_max_profile.append(max(0, pv_max))
            scenario['DPV_max'][str(node)] = pv_max_profile
    
    scenarios = [scenario1, scenario2, scenario3, scenario4]
    
    # 保存场景数据模板，方便手动输入
    save_scenario_template(scenarios)
    
    return scenarios


def save_scenario_template(scenarios: List[Dict]):
    """保存场景数据模板，方便手动输入图4数据"""
    template = {
        'instructions': [
            '请从论文图4中读取四种场景的负荷和光伏数据',
            '并按照以下格式填入数据：',
            '- load: {节点编号: [时段1负荷, 时段2负荷, ..., 时段24负荷]}',
            '- DPV_max: {节点编号: [时段1最大出力, 时段2最大出力, ..., 时段24最大出力]}',
            '',
            '当前数据为示例数据，需要替换为图4中的实际数据'
        ],
        'scenarios': scenarios
    }
    
    with open('scenario_data_template.json', 'w', encoding='utf-8') as f:
        json.dump(template, f, indent=2, ensure_ascii=False)
    
    print("   场景数据模板已保存到 scenario_data_template.json")
    print("   请从论文图4中读取数据并更新该文件")


def load_scenario_from_file(filename: str = 'scenario_data.json') -> List[Dict]:
    """
    从文件加载场景数据
    
    Parameters:
    -----------
    filename : str
        数据文件路径
    
    Returns:
    --------
    List[Dict]
        场景数据列表
    """
    try:
        with open(filename, 'r', encoding='utf-8') as f:
            data = json.load(f)
        return data.get('scenarios', [])
    except FileNotFoundError:
        print(f"警告：文件 {filename} 不存在，使用默认数据")
        return load_scenario_data()


if __name__ == '__main__':
    # 测试数据加载
    print("加载99节点系统数据...")
    network_data = load_99bus_data()
    print(f"节点数: {network_data['num_nodes']}")
    print(f"支路数: {network_data['num_branches']}")
    print(f"DPV节点数: {len(network_data['DPV_nodes'])}")
    
    print("\n加载场景数据...")
    scenario_data = load_scenario_data()
    print(f"场景数: {len(scenario_data)}")
    print(f"时段数: {scenario_data[0]['num_periods']}")

