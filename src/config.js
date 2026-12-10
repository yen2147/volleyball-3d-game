// 游戏常数（单位：公尺、秒）。坐标：x 沿球场长边（球网在 x=0），y 向上，z 沿宽边。
// 玩家队伍（team 0）在 x<0 的半场，电脑队伍（team 1）在 x>0 的半场。
export const C = {
  DT: 1 / 60,          // 固定模拟步长
  G: 9.0,              // 球的重力
  PG: 14,              // 球员跳跃用的重力
  HL: 9,               // 半场长度（标准球场 18 x 9）
  HW: 4.5,             // 半场宽度
  ATTACK_LINE: 3,      // 进攻线（后排球员要在线后起跳才能扣球）
  NET_H: 2.24,         // 球网高度
  NET_HW: 5.0,         // 球网半宽
  BALL_R: 0.15,
  MOVE: 5.0,           // 球员移动速度
  JUMP_V: 5.0,         // 扣球起跳速度（约 0.9m 高）
  BLOCK_V: 4.7,        // 拦网起跳速度
  REACH_R: 1.0,        // 水平可击球距离
  REACH_LOW: 0.2,      // 最低可击球高度
  REACH_TOP: 2.35,     // 站立时最高可击球高度
  CONTACT_H: 3.05,     // 扣球击球点高度
  DIVE_V: 7.5,         // 扑球速度
  DIVE_T: 0.32,        // 扑出去的时间
  DOWN_T: 0.65,        // 扑完趴在地上的时间
  DIVE_RANGE: 2.6,     // 扑球能多够到的距离
  SET_X: 0.9,          // 二传位置（离网距离）
  SET_Z: 0.9,          // 二传位置（往右边偏）
  WIN: 15,             // 一局分数（须领先 2 分）
};

// 6 个人：开局时 1~6 号位依序是 #1(二传) #7 #4 #9 #12 #5。二传固定是 #1，其他人的工作跟着所在区域走。
export const PLAYER_NUMS = [1, 7, 4, 9, 12, 5];
export const ZONE_NAMES = { 1: '右后', 2: '右前', 3: '中前', 4: '左前', 5: '左后', 6: '中后' };
export const ZONE_DUTY = {
  1: '发球、守右后，可以打后排右边进攻',
  2: '右边进攻、拦网',
  3: '快攻、拦中间',
  4: '左边主攻、接发球、拦网',
  5: '接发球、守左后',
  6: '接发球、守中后、打后排攻',
};
export const SETTER_DUTY = '二传：每一球的第二下都由你传，转到哪里都要跑去传；不接发球';

// 战术：slot = 由哪个位置的攻击手打；x/z = 击球点（z 以该队的右手边为正）；apex = 传球最高点
export const TACTICS = [
  { id: 'auto', name: '自动', short: '自动' },
  { id: 'high', name: '四号位高球', short: '4号高球', slot: 'L', x: 1.0, z: -3.3, apex: 6.0 },
  { id: 'quick', name: '快攻', short: '快攻', slot: 'M', x: 0.8, z: 0.3, apex: 3.3 },
  { id: 'right', name: '二号位平拉', short: '2号位', slot: 'R', x: 1.0, z: 3.3, apex: 4.8 },
  { id: 'pipe', name: '后排攻', short: '后排', slot: 'P', x: 3.4, z: 0, apex: 5.2 },
];

export const DIFF = {
  easy:   { name: '简单', aiErr: 0.95, aiSpeed: 0.75, aiMiss: 0.2,  spike: 0.35, react: 0.36, blockReact: 0.42, blockJitter: 0.12, dive: 0.3, smart: 0,   marker: true,  assist: true },
  normal: { name: '普通', aiErr: 0.6,  aiSpeed: 0.88, aiMiss: 0.09, spike: 0.65, react: 0.24, blockReact: 0.3,  blockJitter: 0.07, dive: 0.6, smart: 0.5, marker: true,  assist: false },
  hard:   { name: '困难', aiErr: 0.38, aiSpeed: 1.0,  aiMiss: 0.04, spike: 0.9,  react: 0.14, blockReact: 0.2,  blockJitter: 0.04, dive: 0.9, smart: 1,   marker: false, assist: false },
};
