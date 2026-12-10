// 游戏常数（单位：公尺、秒）。坐标：x 沿球场长边（球网在 x=0），y 向上，z 沿宽边。
// 玩家队伍（team 0）在 x<0 的半场，电脑队伍（team 1）在 x>0 的半场。
export const C = {
  DT: 1 / 60,          // 固定模拟步长
  G: 9.0,              // 球的重力
  PG: 14,              // 球员跳跃用的重力
  HL: 8,               // 半场长度（球场 16 x 8）
  HW: 4,               // 半场宽度
  NET_H: 2.24,         // 球网高度
  NET_HW: 4.6,         // 球网半宽（含标志杆外侧）
  BALL_R: 0.15,
  MOVE: 5.2,           // 球员移动速度
  JUMP_V: 5.0,         // 起跳速度（约 0.9m 高）
  REACH_R: 1.05,       // 水平可击球距离
  REACH_LOW: 0.2,      // 最低可击球高度
  REACH_TOP: 2.35,     // 站立时最高可击球高度
  SET_X: 1.4,          // 二传位置离网距离
  ATTACK_X: 2.4,       // 攻击点离网距离
  WIN: 15,             // 一局分数（须领先 2 分）
};

export const DIFF = {
  easy:   { name: '简单', aiErr: 0.95, aiSpeed: 0.72, aiMiss: 0.2,  spike: 0.3,  react: 0.38, marker: true },
  normal: { name: '普通', aiErr: 0.6,  aiSpeed: 0.88, aiMiss: 0.09, spike: 0.6,  react: 0.24, marker: true },
  hard:   { name: '困难', aiErr: 0.35, aiSpeed: 1.0,  aiMiss: 0.04, spike: 0.88, react: 0.13, marker: false },
};
