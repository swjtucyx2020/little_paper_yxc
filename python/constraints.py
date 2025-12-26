"""
约束条件模块
实现论文中的各种约束条件
"""

import numpy as np
from typing import Dict, List, Callable
from scipy.optimize import NonlinearConstraint, LinearConstraint


def DPV_constraints(model, var_dict: Dict) -> List:
    """
    DPV模型约束
    
    公式(2): 0 <= P_{i,t}^{DPV} <= P_{i,t}^{DPV,max}
    公式(3): (P_{i,t}^{DPV})^2 + (Q_{i,t}^{DPV})^2 <= (S_i^{DPV})^2
    
    Parameters:
    -----------
    model : DPVHostingCapacityModel
        优化模型
    var_dict : Dict
        决策变量字典
    
    Returns:
    --------
    List
        约束条件列表
    """
    constraints = []
    
    num_DPV = len(model.DPV_nodes)
    
    # 约束(2): P_DPV上下界（已在bounds中处理）
    
    # 约束(3): 容量约束
    def capacity_constraint(x):
        """DPV容量约束"""
        var_dict = model._parse_variables(x)
        violations = []
        
        for s in range(model.num_scenarios):
            for t in range(model.num_time_periods):
                for i, node in enumerate(model.DPV_nodes):
                    idx_P = s * model.num_time_periods * num_DPV + t * num_DPV + i
                    idx_Q = idx_P + num_DPV * model.num_time_periods * model.num_scenarios
                    
                    P = var_dict['P_DPV'][idx_P]
                    Q = var_dict['Q_DPV'][idx_Q]
                    S_max = model.network_data['DPV_capacity'][node]
                    
                    # (P^2 + Q^2) <= S^2
                    violation = P**2 + Q**2 - S_max**2
                    violations.append(violation)
        
        return np.array(violations)
    
    constraints.append(NonlinearConstraint(
        capacity_constraint,
        -np.inf, 0,
        name='DPV_capacity'
    ))
    
    return constraints


def power_flow_constraints(model, var_dict: Dict) -> List:
    """
    潮流模型约束
    
    包括：
    - 功率平衡约束
    - 电压约束
    - 电流约束
    
    Parameters:
    -----------
    model : DPVHostingCapacityModel
        优化模型
    var_dict : Dict
        决策变量字典
    
    Returns:
    --------
    List
        约束条件列表
    """
    constraints = []
    
    # 这里需要实现潮流计算
    # 由于潮流计算较复杂，这里提供框架
    
    def power_balance_constraint(x):
        """功率平衡约束"""
        var_dict = model._parse_variables(x)
        violations = []
        
        # 对每个场景、每个时段、每个节点
        for s in range(model.num_scenarios):
            scenario = model.scenario_data[s]
            for t in range(model.num_time_periods):
                for node in model.all_nodes:
                    # 注入功率 = 负荷功率 - DPV出力 + 无功补偿
                    # 这里简化处理，实际需要完整的潮流计算
                    pass
        
        return np.array(violations)
    
    # 电压约束: V_min <= V <= V_max
    V_min = 0.95  # p.u.
    V_max = 1.05  # p.u.
    
    def voltage_constraint(x):
        """电压约束"""
        # 需要潮流计算得到电压
        # 这里简化处理
        return np.array([])
    
    constraints.append(NonlinearConstraint(
        voltage_constraint,
        V_min, V_max,
        name='voltage'
    ))
    
    return constraints


def transformer_constraints(model, var_dict: Dict) -> List:
    """
    变压器调节模型约束
    
    包括：
    - 变压器档位约束
    - 电压降落约束
    
    Parameters:
    -----------
    model : DPVHostingCapacityModel
        优化模型
    var_dict : Dict
        决策变量字典
    
    Returns:
    --------
    List
        约束条件列表
    """
    constraints = []
    
    num_transformers = model.network_data.get('num_transformers', 0)
    
    if num_transformers > 0:
        # 变压器档位约束（已在bounds中处理）
        # 电压降落约束需要结合潮流计算
        
        def transformer_voltage_constraint(x):
            """变压器电压约束"""
            # 需要结合潮流计算
            return np.array([])
        
        constraints.append(NonlinearConstraint(
            transformer_voltage_constraint,
            -np.inf, np.inf,
            name='transformer_voltage'
        ))
    
    return constraints


def transfer_reconfiguration_constraints(model, var_dict: Dict) -> List:
    """
    转供重构约束
    
    核心要求：确保每个负荷节点都有电源节点给其供电
    
    包括：
    - 网络拓扑约束（确保网络连通且无环）
    - 每个负荷节点必须连接到电源节点
    
    Parameters:
    -----------
    model : DPVHostingCapacityModel
        优化模型
    var_dict : Dict
        决策变量字典
    
    Returns:
    --------
    List
        约束条件列表
    """
    constraints = []
    
    def connectivity_constraint(x):
        """
        连通性约束：确保每个负荷节点都能连接到电源节点
        
        这需要图论算法来检查连通性
        """
        var_dict = model._parse_variables(x)
        violations = []
        
        # 获取开关状态
        switch_status = var_dict.get('switch_status', [])
        
        # 构建网络拓扑
        # 这里需要根据开关状态构建图，然后检查连通性
        # 简化处理：确保至少有一个开关闭合，连接负荷节点到电源节点
        
        # 实际实现需要使用图论算法（如DFS/BFS）检查连通性
        # 这里提供框架
        
        return np.array(violations)
    
    def radiality_constraint(x):
        """
        辐射状约束：确保网络是辐射状的（无环）
        """
        var_dict = model._parse_variables(x)
        violations = []
        
        # 检查是否存在环路
        # 可以使用并查集或DFS检测环路
        
        return np.array(violations)
    
    constraints.append(NonlinearConstraint(
        connectivity_constraint,
        0, 0,  # 必须满足
        name='connectivity'
    ))
    
    constraints.append(NonlinearConstraint(
        radiality_constraint,
        0, 0,  # 必须满足
        name='radiality'
    ))
    
    return constraints


def reactive_power_control_constraints(model, var_dict: Dict) -> List:
    """
    无功控制约束
    
    包括：
    - CB（电容器组）约束
    - SVC（静止无功补偿器）约束
    
    Parameters:
    -----------
    model : DPVHostingCapacityModel
        优化模型
    var_dict : Dict
        决策变量字典
    
    Returns:
    --------
    List
        约束条件列表
    """
    constraints = []
    
    # CB约束（已在bounds中处理）
    # SVC约束（已在bounds中处理）
    
    # 可以添加其他约束，如：
    # - 无功功率平衡
    # - 电压无功协调控制
    
    return constraints


def check_connectivity(adjacency_matrix: np.ndarray, source_nodes: List[int], 
                      load_nodes: List[int]) -> bool:
    """
    检查网络连通性
    
    使用深度优先搜索（DFS）检查每个负荷节点是否能到达电源节点
    
    Parameters:
    -----------
    adjacency_matrix : np.ndarray
        邻接矩阵
    source_nodes : List[int]
        电源节点列表
    load_nodes : List[int]
        负荷节点列表
    
    Returns:
    --------
    bool
        是否所有负荷节点都能连接到电源节点
    """
    num_nodes = len(adjacency_matrix)
    visited = np.zeros(num_nodes, dtype=bool)
    
    # 从所有电源节点开始DFS
    def dfs(node):
        visited[node] = True
        for neighbor in range(num_nodes):
            if adjacency_matrix[node][neighbor] > 0 and not visited[neighbor]:
                dfs(neighbor)
    
    # 从每个电源节点开始搜索
    for source in source_nodes:
        if not visited[source - 1]:  # 节点编号从1开始
            dfs(source - 1)
    
    # 检查所有负荷节点是否都被访问
    for load in load_nodes:
        if not visited[load - 1]:
            return False
    
    return True


def check_radiality(adjacency_matrix: np.ndarray) -> bool:
    """
    检查网络是否为辐射状（无环）
    
    使用DFS检测环路
    
    Parameters:
    -----------
    adjacency_matrix : np.ndarray
        邻接矩阵
    
    Returns:
    --------
    bool
        是否为辐射状网络
    """
    num_nodes = len(adjacency_matrix)
    visited = np.zeros(num_nodes, dtype=bool)
    parent = -np.ones(num_nodes, dtype=int)
    
    def has_cycle(node, par):
        visited[node] = True
        for neighbor in range(num_nodes):
            if adjacency_matrix[node][neighbor] > 0:
                if not visited[neighbor]:
                    parent[neighbor] = node
                    if has_cycle(neighbor, node):
                        return True
                elif neighbor != par:
                    return True
        return False
    
    # 检查每个连通分量
    for i in range(num_nodes):
        if not visited[i]:
            if has_cycle(i, -1):
                return False
    
    return True

