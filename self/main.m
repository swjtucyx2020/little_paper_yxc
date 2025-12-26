%% 初始各节点有功负荷容量
load("case69.mat");
mpc.pload_prim = bus(:,3);
mpc.qload_prim = bus(:,4);
%这里的第1号节点的初始值PQ为0，因为它是平衡节点。
%% 风机总出力(24小时)
mpc.wind = [0 0 0 0 0 0 0.05  0.20 0.45 0.70 0.85 0.95 1 0.98 0.90 0.75 0.60 0.40 0.15 0.0 0.0 0.0 0.0 0.0];
% plot(mpc.wind)
%% 有功负荷需求（这里可能指的是风电场本地有功负荷需求，但数值不应该比发电还大）
mpc.pload = 25*[0.4 0.4 0.4 0.3 0.3 0.4 0.6 0.80 0.9 1.0 1.0 1.0 0.8 1.0 1.0 1.0 1.0 0.95 0.8 0.80 0.70 0.6 0.5 0.40];
% plot(mpc.pload)
%% 支路
PV_pre=[50*mpc.wind;10*mpc.wind;50*mpc.wind;10*mpc.wind;10*mpc.wind;50*mpc.wind;10*mpc.wind];% 50 10 50 10 10 50 10     
%% 1.设参
wind = mpc.wind;    
pload = mpc.pload; %负荷曲线形状    
pload_prim = mpc.pload_prim/1000;  %化为MW
qload_prim = mpc.qload_prim/1000;
pload = pload_prim*pload;   %得到33*24的负荷值，每一个时间段每个节点的负荷
qload = qload_prim*mpc.pload;   
pload3=pload;
branch(:,3) = branch(:,3)*1/(35^2)/2;%求阻抗标幺值      
branch(:,4) = branch(:,4)*1/(35^2)/2;
R = branch(:,3);            
X = branch(:,4);
T = 24;%时段数为24小时             
nb = 69;%节点数            
nl = 68;%支路数           

nwt = 7;%2个风机     
ness = 7;%ESS数      
upstream = zeros(nb,nl);%末节点
dnstream = zeros(nb,nl);%首节点
for i = [1:26,28:34,36:38,40,42:53,55,57,59:68]
    upstream(i,i)=1;
end
upstream(3,27)=1;
upstream(4,35)=1;
upstream(8,39)=1;
upstream(9,41)=1;
upstream(11,54)=1;
upstream(12,56)=1;
upstream(3,58)=1;
for i = 1:68
    dnstream(i+1,i)=1;
end
Vmax = [1.06*1.06*ones(nb-1,T)
        1.06*1.06*ones(1,T)];
Vmin = [0.94*0.94*ones(nb-1,T)
        0.94*0.94*ones(1,T)];%加入变压器后，根节点前移，因此不是恒定值1.06
Pgmax = [250*ones(1,T)
         zeros(nb-1,T)];
Pgmin = [-250*ones(1,T)
         zeros(nb-1,T)];
Qgmax = [150*ones(1,T)
         zeros(nb-1,T)];
Qgmin = [-150*ones(1,T)
         zeros(nb-1,T)];
%%增大负荷值
%% 2.设变量
V = sdpvar(nb,T);%电压的平方
I = sdpvar(nl,T);%支路电流的平方
P = sdpvar(nl,T);%线路有功（是不是平方我就不清楚了，应该不是）
Q = sdpvar(nl,T);%线路无功
Pg = sdpvar(nb,T);%发电机有功
Qg = sdpvar(nb,T);%发电机无功
p_wt = sdpvar(nwt,T);%风机有功     
p_dch = sdpvar(ness,T);   %ESS放电功率
p_ch = sdpvar(ness,T);   %ESS充电功率
u_dch = binvar(ness,T);%ESS放电状态
u_ch = binvar(ness,T);%ESS充电状态
E_ess = sdpvar(ness,25);%ESS的电量，这个25的原因要搞懂才能理解储能一天开始结束时刻（首末）功率相等的意思
%% 3.设约束
C = [];        
%% 储能装置（ESS）约束       
%充放电状态约束        
C = [C, u_dch + u_ch <= ones(ness,T)];%表示充电，放电，不充不放三种状态
%功率约束
for i=1:ness
    if i==2||i==5||i==4||i==7
C = [C, 0 <= p_dch <= u_dch*0.3*10];
C = [C, 0 <= p_ch <= u_ch*0.3*10];
    end
    if i==1||i==3||i==6
C = [C, 0 <= p_dch <= u_dch*0.3*50];
C = [C, 0 <= p_ch <= u_ch*0.3*50]; 
    end
end
%容量约束
for t = 1:24  
    for i= 1:ness
        C = [C, E_ess(i,t+1) == E_ess(i,t) + 0.9*p_ch(i,t) - 1.11*p_dch(i,t)];   %效率
    end
end

C = [C, E_ess(:,1) == E_ess(:,25)];
for i=1:ness
    if i==2||i==5||i==4||i==7
C = [C, 2*ones(1,T+1) <= E_ess(i,:) <= 9*ones(1,T+1)];
    end
    if i==1||i==3||i==6
     C = [C, 10*ones(1,T+1) <= E_ess(i,:) <= 45*ones(1,T+1)];
    end
end
%投入节点选择（两电池充放电状态）
P_dch = [zeros(2,T);p_dch(1,:);zeros(5,T);p_dch(3,:);p_dch(6,:);zeros(16,T);p_dch(2,:);zeros(7,T);p_dch(5,:);zeros(18,T);p_dch(4,:);zeros(14,T);p_dch(7,:)];   %电池放在第15节点和第32节点
P_ch = [zeros(2,T);p_ch(1,:);zeros(5,T);p_ch(3,:);p_ch(6,:);zeros(16,T);p_ch(2,:);zeros(7,T);p_ch(5,:);zeros(18,T);p_ch(4,:);zeros(14,T);p_ch(7,:)];

%% 风机（光伏)约束   
for i=1:7
    if i==2||i==5||i==4||i==7
C = [C, 0 <= p_wt(i,:),   p_wt(i,:) <= 10*wind]; 
    end
    if i==3||i==6||i==1
C = [C, 0 <= p_wt(i,:),   p_wt(i,:) <= 50*wind]; 
    end
%     if i==1
%     C = [C, 0 <= p_wt(i,:),   p_wt(i,13) <= 50*wind(1,13)-9 ]
%     end
end
%  for t= [1:12,14:24]
% C = [C, 0 <= p_wt(1,t),   p_wt(1,t) <= 50*wind(1,t)];
%  end
P_wt = [zeros(2,T);p_wt(1,:);zeros(5,T);p_wt(3,:);p_wt(6,:);zeros(16,T);p_wt(2,:);zeros(7,T);p_wt(5,:);zeros(18,T);p_wt(4,:);zeros(14,T);p_wt(7,:)];     %风机放在17和32节点

%% 潮流约束
%节点功率约束
Pin = dnstream*P - dnstream*(I.*(R*ones(1,T))) - upstream*P;%节点净注入有功
Qin = dnstream*Q - dnstream*(I.*(X*ones(1,T))) - upstream*Q;%节点净注入无功
C = [C,  pload + P_ch == Pin + Pg + P_wt + P_dch];
C = [C,  qload == Qg + Qin];
% %欧姆定律约束（支路首尾电压约束）
C = [C, V(branch(:,2),:) == V(branch(:,1),:) - 2*(R*ones(1,24)).*P - 2*(X*ones(1,24)).*Q + ((R.^2 + X.^2)*ones(1,24)).*I];
% 二阶锥约束（支路功率约束）（考虑了损耗和分流）
for i=1:nl
    for t=1:T
    C = [C, cone([2*P(i,t),2*Q(i,t),I(i,t)-V(branch(i,1),t)]',I(i,t)+V(branch(i,1),t))];
    end
end
%% 通用约束
%节点电压约束
C = [C, Vmin <= V , V <= Vmax];
%发电机功率约束
C = [C, Pgmin <= Pg , Pg <= Pgmax , Qgmin <= Qg , Qg <= Qgmax];
%支路电流约束
C = [C, 0 <= I , I <= Inf];   %随手一设（越大代表导线粗，价格贵）

%% 4.设目标函数
objective = sum(sum(I.*(R*ones(1,T)))) + sum(sum(PV_pre-p_wt)) +0.03*sum(sum(P_ch)) + 0.1*sum(abs(Pg(1,:)));
% sum(sum(PV_pre-p_wt))+ 
%% 5.设求解器
ops = sdpsettings('verbose', 1, 'solver', 'cplex');
ops.cplex= cplexoptimset('cplex');%这两句修改收敛间隙，使MIP问题跑的更快，酌情使用
ops.cplex.mip.tolerances.absmipgap = 0.01;
% 将求解器改为Gurobi
% ops = sdpsettings('verbose', 1, 'solver', 'gurobi','debug',1);

% 设置Gurobi的MIP容差参数（绝对间隙）
% ops.gurobi.MIPGapAbs = 0.01;  % 绝对间隙
% ops.gurobi.TuneTimeLimit = 600;
%sol = optimize(C);
sol = optimize(C,objective,ops);

%% 6.分析错误标志
if sol.problem == 0
    disp('succcessful solved');
else
    disp('error');
    yalmiperror(sol.problem)
end
Pg = value(Pg);
P_wt = value(p_wt);
P_dch = value(p_dch);
P_ch = value(p_ch);
Obj_qu3 = value(objective);
Pin = value(Pin);
P = value(P);
I = value(I);
Ele_1=[Pg(1,:);sum(P_dch);-sum(P_ch)];
e=bar(Ele_1','stacked');
color=[0.11765,0.56471,1;1,0.84314,0;1,0.5,0];
for i=1:3
set(e(i),'FaceColor',color(i,:));
end
hold on
plot(sum(pload),'k-o','LineWidth',1.5,'MarkerSize',4);
hold on
plot(sum(P_wt),'r-o','LineWidth',1.5,'MarkerFaceColor','r','MarkerSize',4);
xlabel('时间/h');
ylabel('功率/MW');
legend('与上层电网交互功率','放电功率','充电功率','电负荷','光伏发电');
legend('boxoff');
save("test1.mat")
