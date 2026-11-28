/// 从同一个首页日期生成展开与收起文案。
({String full, String compact}) formatHomeHeaderDate(DateTime date) {
  final compact = '${date.month}月${date.day}日';
  final weekday = '一二三四五六日'[date.weekday - 1];
  return (full: '$compact，星期$weekday', compact: compact);
}
