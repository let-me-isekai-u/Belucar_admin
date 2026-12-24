import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

abstract final class AdminColors {
  static final night = ValueNotifier(false);
  static Color get surface =>
      night.value ? const Color(0xff172927) : Colors.white;
  static const solid = forest;
  static const forest = Color(0xff073D37);
  static Color get teal =>
      night.value ? const Color(0xff6FE0C1) : const Color(0xff006956);
  static Color get mint =>
      night.value ? const Color(0xff19413A) : const Color(0xffEAF6F2);
  static const gold = Color(0xffFFD584);
  static Color get ink =>
      night.value ? const Color(0xffE4F2EE) : const Color(0xff18212D);
  static Color get muted =>
      night.value ? const Color(0xffACC4BF) : const Color(0xff526172);
  static Color get line =>
      night.value ? const Color(0xff354F4B) : const Color(0xffDEE4EB);
  static Color get canvas =>
      night.value ? const Color(0xff0D1919) : Colors.white;
  static Color get amber =>
      night.value ? const Color(0xffFFD08F) : const Color(0xff925000);
  static Color get blue =>
      night.value ? const Color(0xff94C9FF) : const Color(0xff205D94);
  static Color get red =>
      night.value ? const Color(0xffFFA5AA) : const Color(0xffB12E3E);
}

ThemeData adminTheme() {
  final c = AdminColors.teal;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: c,
        brightness: AdminColors.night.value
            ? Brightness.dark
            : Brightness.light,
      ).copyWith(
        primary: c,
        onPrimary: AdminColors.night.value ? AdminColors.forest : Colors.white,
        primaryContainer: AdminColors.mint,
        onPrimaryContainer: AdminColors.ink,
        surface: AdminColors.surface,
        onSurface: AdminColors.ink,
        onSurfaceVariant: AdminColors.muted,
        outlineVariant: AdminColors.line,
        error: AdminColors.red,
      );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: Color(0xffA2AFBC)),
  );
  return base.copyWith(
    scaffoldBackgroundColor: AdminColors.canvas,
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AdminColors.surface,
      indicatorColor: AdminColors.mint,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? AdminColors.teal
              : AdminColors.muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? AdminColors.ink
              : AdminColors.muted,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: AdminColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AdminColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    textTheme: base.textTheme.copyWith(
      titleLarge: TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        color: AdminColors.ink,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: AdminColors.ink,
      ),
      bodyMedium: TextStyle(fontSize: 14, height: 1.42, color: AdminColors.ink),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AdminColors.surface,
      foregroundColor: AdminColors.ink,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      scrolledUnderElevation: 0.5,
      titleTextStyle: TextStyle(
        color: AdminColors.ink,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    cardTheme: CardThemeData(
      color: AdminColors.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: shape.copyWith(side: BorderSide(color: AdminColors.line)),
    ),
    dividerTheme: DividerThemeData(
      color: AdminColors.line,
      space: 24,
      thickness: 1,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AdminColors.surface,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(width: 2, color: c),
      ),
      errorMaxLines: 3,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: shape,
        backgroundColor: AdminColors.solid,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 50),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: shape,
        minimumSize: const Size(48, 48),
        side: BorderSide(color: AdminColors.line),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Color(0xff27323D),
      contentTextStyle: TextStyle(color: Colors.white),
      actionTextColor: AdminColors.gold,
    ),
  );
}

final _vnd = NumberFormat.currency(
  locale: 'vi_VN',
  symbol: 'đ',
  decimalDigits: 0,
);
String money(num amount) => _vnd.format(amount);

String displayTime(String raw) {
  final date = DateTime.tryParse(raw);
  if (date == null) return raw.isEmpty ? 'Chưa có giờ' : raw;
  final vn = date.isUtc ? date.add(const Duration(hours: 7)) : date;
  return DateFormat('HH:mm • dd/MM/yyyy').format(vn);
}

class AdminBody extends StatelessWidget {
  const AdminBody({super.key, required this.child, this.width = 680});
  final Widget child;
  final double width;
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: child,
      ),
    ),
  );
}

class AdminLogo extends StatelessWidget {
  const AdminLogo({super.key, this.size = 48});
  final double size;
  @override
  Widget build(BuildContext context) => ClipOval(
    child: SizedBox.square(
      dimension: size,
      child: Transform.scale(
        scale: 1.28,
        child: Image.asset(
          'lib/assets/admin_dong_duong.png',
          cacheWidth: 288,
          excludeFromSemantics: true,
        ),
      ),
    ),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

class AdminPanel extends StatelessWidget {
  const AdminPanel({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class MenuEntryTile extends StatelessWidget {
  const MenuEntryTile(
    this.title,
    this.icon,
    this.onTap, {
    super.key,
    this.caption,
    this.color,
    this.external = false,
  });
  final String title;
  final IconData icon;
  final String? caption;
  final Color? color;
  final VoidCallback onTap;
  final bool external;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: (color ?? AdminColors.teal).withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color ?? AdminColors.teal, size: 23),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (caption != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    caption!,
                    style: TextStyle(fontSize: 13, color: AdminColors.muted),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            external ? Icons.open_in_new_rounded : Icons.chevron_right_rounded,
            color: AdminColors.muted,
            size: external ? 18 : 22,
            semanticLabel: external ? 'Mở trình duyệt' : null,
          ),
        ],
      ),
    ),
  );
}

class MenuGroup extends StatelessWidget {
  const MenuGroup(this.items, {super.key});
  final List<Widget> items;
  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (i, item) in items.indexed) ...[
          if (i > 0) const Divider(height: 1, indent: 69),
          item,
        ],
      ],
    ),
  );
}

class StateMessage extends StatelessWidget {
  const StateMessage(
    this.title, {
    super.key,
    this.detail,
    this.icon = Icons.inbox_outlined,
    this.retry,
    this.action = 'Tải lại',
  });
  final String title;
  final String? detail;
  final IconData icon;
  final VoidCallback? retry;
  final String action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 32),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircleAvatar(
          radius: 28,
          backgroundColor: AdminColors.mint,
          child: Icon(icon, size: 28, color: AdminColors.teal),
        ),
        const SizedBox(height: 14),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (detail != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              detail!,
              textAlign: TextAlign.center,
              style: TextStyle(color: AdminColors.muted),
            ),
          ),
        if (retry != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: OutlinedButton.icon(
              onPressed: retry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(action),
            ),
          ),
      ],
    ),
  );
}

class StatusLabel extends StatelessWidget {
  const StatusLabel(this.label, this.color, {super.key});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w700),
    ),
  );
}

class InfoLine extends StatelessWidget {
  const InfoLine(this.icon, this.value, {super.key, this.color, this.label});
  final IconData icon;
  final String value;
  final String? label;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            icon,
            size: 17,
            color: color ?? AdminColors.muted,
            semanticLabel: label,
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(value.trim().isEmpty ? 'Chưa có thông tin' : value),
        ),
      ],
    ),
  );
}

class Stops extends StatelessWidget {
  const Stops(this.from, this.to, {super.key});
  final String from, to;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      InfoLine(
        Icons.trip_origin_rounded,
        from,
        label: 'Điểm đón',
        color: AdminColors.teal,
      ),
      InfoLine(
        Icons.location_on_rounded,
        to,
        label: 'Điểm trả',
        color: AdminColors.red,
      ),
    ],
  );
}

class ValuePair extends StatelessWidget {
  const ValuePair(
    this.firstLabel,
    this.first,
    this.secondLabel,
    this.second, {
    super.key,
  });
  final String firstLabel, first, secondLabel, second;
  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    spacing: 16,
    runSpacing: 8,
    children: [
      for (final (label, value) in [(firstLabel, first), (secondLabel, second)])
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(color: AdminColors.muted, fontSize: 12),
            ),
            Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: label == firstLabel ? AdminColors.teal : AdminColors.ink,
              ),
            ),
          ],
        ),
    ],
  );
}
