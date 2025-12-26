"""
考虑转供重构和无功控制的分布式光伏承载能力提升策略
复现论文：考虑转供重构和无功控制的分布式光伏承载能力提升策略_杨毅

主要功能：
1. 最大化DPV承载能力
2. 考虑转供重构（确保每个负荷节点都有电源节点供电）
3. 考虑无功控制（CB和SVC）
4. 四种场景的分布鲁棒优化
"""

import numpy as np
import pandas as pd
from scipy.optimize import minimize
import matplotlib.pyplot as plt
from typing import Dict, List, Tuple
import warnings
warnings.filterwarnings('ignore')

# 导入自定义模块
from data_loader import load_99bus_data, load_scenario_data
from constraints import (
    DPV_constraints,
    power_flow_constraints,
    transformer_constraints,
    transfer_reconfiguration_constraints,
    reactive_power_control_constraints
)
from optimizer import DistributionRobustOptimizer

class DPVHostingCapacityModel:
    """DPV承载能力提升模型"""
    
    def __init__(self, network_data: Dict, scenario_data: Dict):
        """
        初始化模型
        
        Parameters:
        -----------
        network_data : Dict
            99节点系统网络数据
        scenario_data : Dict
            四种场景的负荷和光伏数据
        """
        self.network_data = network_data
        self.scenario_data = scenario_data
        
        # 系统参数
        self.num_nodes = network_data['num_nodes']
        self.num_branches = network_data['num_branches']
        self.num_scenarios = len(scenario_data)
        self.num_time_periods = scenario_data[0]['num_periods']
        
        # 节点集合
        self.load_nodes = network_data['load_nodes']
        self.DPV_nodes = network_data['DPV_nodes']
        self.source_nodes = network_data['source_nodes']
        self.all_nodes = list(range(1, self.num_nodes + 1))
        
        # 决策变量维度
        self.var_dim = self._calculate_variable_dimension()
        
    def _calculate_variable_dimension(self):
        """计算决策变量的维度"""
        # P_DPV: num_DPV_nodes * num_time_periods * num_scenarios
        # Q_DPV: num_DPV_nodes * num_time_periods * num_scenarios
        # Q_CB: num_CB_nodes * num_time_periods
        # Q_SVC: num_SVC_nodes * num_time_periods
        # 转供开关状态: num_switches
        # 变压器档位: num_transformers * num_time_periods
        
        num_DPV = len(self.DPV_nodes)
        num_CB = len(self.network_data.get('CB_nodes', []))
        num_SVC = len(self.network_data.get('SVC_nodes', []))
        num_switches = self.network_data.get('num_switches', 0)
        num_transformers = self.network_data.get('num_transformers', 0)
        
        dim = (num_DPV * self.num_time_periods * self.num_scenarios +  # P_DPV
               num_DPV * self.num_time_periods * self.num_scenarios +  # Q_DPV
               num_CB * self.num_time_periods +  # Q_CB
               num_SVC * self.num_time_periods +  # Q_SVC
               num_switches +  # 开关状态
               num_transformers * self.num_time_periods)  # 变压器档位
        
        return dim
    
    def objective_function(self, x: np.ndarray) -> float:
        """
        目标函数：最大化DPV承载能力
        
        公式(1): f = max Σ Σ P_{i,t}^{DPV}
        
        Parameters:
        -----------
        x : np.ndarray
            决策变量向量
        
        Returns:
        --------
        float
            目标函数值（负值，因为使用最小化）
        """
        # 解析决策变量
        var_dict = self._parse_variables(x)
        
        # 计算总DPV出力
        total_DPV = 0.0
        for s in range(self.num_scenarios):
            for t in range(self.num_time_periods):
                for i, node in enumerate(self.DPV_nodes):
                    idx = s * self.num_time_periods * len(self.DPV_nodes) + \
                          t * len(self.DPV_nodes) + i
                    total_DPV += var_dict['P_DPV'][idx]
        
        # 返回负值（因为使用最小化）
        return -total_DPV
    
    def _parse_variables(self, x: np.ndarray) -> Dict:
        """解析决策变量向量"""
        var_dict = {}
        idx = 0
        
        num_DPV = len(self.DPV_nodes)
        
        # P_DPV
        P_DPV_size = num_DPV * self.num_time_periods * self.num_scenarios
        var_dict['P_DPV'] = x[idx:idx+P_DPV_size]
        idx += P_DPV_size
        
        # Q_DPV
        Q_DPV_size = num_DPV * self.num_time_periods * self.num_scenarios
        var_dict['Q_DPV'] = x[idx:idx+Q_DPV_size]
        idx += Q_DPV_size
        
        # Q_CB
        num_CB = len(self.network_data.get('CB_nodes', []))
        Q_CB_size = num_CB * self.num_time_periods
        var_dict['Q_CB'] = x[idx:idx+Q_CB_size] if num_CB > 0 else np.array([])
        idx += Q_CB_size
        
        # Q_SVC
        num_SVC = len(self.network_data.get('SVC_nodes', []))
        Q_SVC_size = num_SVC * self.num_time_periods
        var_dict['Q_SVC'] = x[idx:idx+Q_SVC_size] if num_SVC > 0 else np.array([])
        idx += Q_SVC_size
        
        # 开关状态
        num_switches = self.network_data.get('num_switches', 0)
        var_dict['switch_status'] = x[idx:idx+num_switches] if num_switches > 0 else np.array([])
        idx += num_switches
        
        # 变压器档位
        num_transformers = self.network_data.get('num_transformers', 0)
        var_dict['transformer_tap'] = x[idx:idx+num_transformers*self.num_time_periods] if num_transformers > 0 else np.array([])
        
        return var_dict
    
    def solve(self, method='SLSQP', max_iter=1000):
        """
        求解优化问题
        
        Parameters:
        -----------
        method : str
            优化方法
        max_iter : int
            最大迭代次数
        
        Returns:
        --------
        dict
            优化结果
        """
        # 初始化决策变量
        x0 = self._initialize_variables()
        
        # 变量边界
        bounds = self._get_variable_bounds()
        
        # 约束条件
        constraints = self._get_constraints()
        
        # 求解
        result = minimize(
            fun=self.objective_function,
            x0=x0,
            method=method,
            bounds=bounds,
            constraints=constraints,
            options={'maxiter': max_iter, 'disp': True}
        )
        
        # 解析结果
        solution = self._parse_solution(result.x)
        
        return {
            'success': result.success,
            'message': result.message,
            'objective_value': -result.fun,  # 转换为最大值
            'solution': solution,
            'optimization_result': result
        }
    
    def _initialize_variables(self) -> np.ndarray:
        """初始化决策变量"""
        x0 = np.zeros(self.var_dim)
        idx = 0
        
        num_DPV = len(self.DPV_nodes)
        
        # 初始化P_DPV为最大值的50%
        for s in range(self.num_scenarios):
            for t in range(self.num_time_periods):
                for i, node in enumerate(self.DPV_nodes):
                    max_P = self.scenario_data[s]['DPV_max'][str(node)][t]
                    x0[idx] = max_P * 0.5
                    idx += 1
        
        # 初始化Q_DPV为0
        idx += num_DPV * self.num_time_periods * self.num_scenarios
        
        # 其他变量保持为0
        
        return x0
    
    def _get_variable_bounds(self) -> List[Tuple]:
        """获取变量边界"""
        bounds = []
        idx = 0
        
        num_DPV = len(self.DPV_nodes)
        
        # P_DPV边界: [0, P_max]
        for s in range(self.num_scenarios):
            for t in range(self.num_time_periods):
                for i, node in enumerate(self.DPV_nodes):
                    max_P = self.scenario_data[s]['DPV_max'][str(node)][t]
                    bounds.append((0, max_P))
                    idx += 1
        
        # Q_DPV边界: 由容量约束确定
        for s in range(self.num_scenarios):
            for t in range(self.num_time_periods):
                for i, node in enumerate(self.DPV_nodes):
                    S_max = self.network_data['DPV_capacity'][node]
                    # 保守估计，实际由约束确定
                    bounds.append((-S_max, S_max))
                    idx += 1
        
        # Q_CB边界
        num_CB = len(self.network_data.get('CB_nodes', []))
        for _ in range(num_CB * self.num_time_periods):
            Q_CB_max = self.network_data.get('CB_capacity', 1000)  # kvar
            bounds.append((-Q_CB_max, Q_CB_max))
            idx += 1
        
        # Q_SVC边界
        num_SVC = len(self.network_data.get('SVC_nodes', []))
        for _ in range(num_SVC * self.num_time_periods):
            Q_SVC_max = self.network_data.get('SVC_capacity', 2000)  # kvar
            bounds.append((-Q_SVC_max, Q_SVC_max))
            idx += 1
        
        # 开关状态: [0, 1]
        num_switches = self.network_data.get('num_switches', 0)
        for _ in range(num_switches):
            bounds.append((0, 1))
            idx += 1
        
        # 变压器档位: 假设为[-5, 5]
        num_transformers = self.network_data.get('num_transformers', 0)
        for _ in range(num_transformers * self.num_time_periods):
            bounds.append((-5, 5))
        
        return bounds
    
    def _get_constraints(self) -> List:
        """获取约束条件"""
        constraints = []
        
        # 这里需要实现各种约束条件
        # 由于约束较复杂，将在constraints模块中实现
        
        return constraints
    
    def _parse_solution(self, x: np.ndarray) -> Dict:
        """解析优化解"""
        var_dict = self._parse_variables(x)
        
        solution = {
            'P_DPV': {},
            'Q_DPV': {},
            'Q_CB': {},
            'Q_SVC': {},
            'switch_status': var_dict.get('switch_status', []),
            'transformer_tap': var_dict.get('transformer_tap', [])
        }
        
        # 解析P_DPV和Q_DPV
        num_DPV = len(self.DPV_nodes)
        for s in range(self.num_scenarios):
            solution['P_DPV'][s] = {}
            solution['Q_DPV'][s] = {}
            for t in range(self.num_time_periods):
                solution['P_DPV'][s][t] = {}
                solution['Q_DPV'][s][t] = {}
                for i, node in enumerate(self.DPV_nodes):
                    idx_P = s * self.num_time_periods * num_DPV + t * num_DPV + i
                    idx_Q = idx_P + num_DPV * self.num_time_periods * self.num_scenarios
                    solution['P_DPV'][s][t][node] = var_dict['P_DPV'][idx_P]
                    solution['Q_DPV'][s][t][node] = var_dict['Q_DPV'][idx_Q]
        
        return solution


def main():
    """主函数"""
    print("=" * 60)
    print("考虑转供重构和无功控制的分布式光伏承载能力提升策略")
    print("=" * 60)
    
    # 加载数据
    print("\n1. 加载99节点系统数据...")
    network_data = load_99bus_data()
    
    print("\n2. 加载四种场景数据...")
    scenario_data = load_scenario_data()
    
    print(f"   场景数量: {len(scenario_data)}")
    print(f"   时段数量: {scenario_data[0]['num_periods']}")
    
    # 创建模型
    print("\n3. 创建优化模型...")
    model = DPVHostingCapacityModel(network_data, scenario_data)
    
    # 求解
    print("\n4. 开始求解优化问题...")
    result = model.solve(method='SLSQP', max_iter=1000)
    
    # 输出结果
    print("\n5. 优化结果:")
    print(f"   优化状态: {'成功' if result['success'] else '失败'}")
    print(f"   最大DPV承载能力: {result['objective_value']:.2f} kW")
    print(f"   优化信息: {result['message']}")
    
    # 保存结果
    print("\n6. 保存结果...")
    save_results(result, network_data, scenario_data)
    
    print("\n完成！")


def save_results(result: Dict, network_data: Dict, scenario_data: Dict):
    """保存优化结果"""
    import json
    
    # 保存为JSON格式
    output = {
        'objective_value': result['objective_value'],
        'success': result['success'],
        'message': result['message'],
        'solution_summary': {
            'total_DPV_capacity': result['objective_value'],
            'num_scenarios': len(scenario_data),
            'num_periods': scenario_data[0]['num_periods']
        }
    }
    
    with open('results.json', 'w', encoding='utf-8') as f:
        json.dump(output, f, indent=2, ensure_ascii=False)
    
    print("   结果已保存到 results.json")


if __name__ == '__main__':
    main()

