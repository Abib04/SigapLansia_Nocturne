import 'package:flutter/material.dart';
import 'app_theme.dart';

/// Locally bundled Stitch illustrations. Text labels describe every action.
class CareArt extends StatelessWidget {
  const CareArt(
    this.name, {
    super.key,
    required this.height,
    this.width,
    this.cover = false,
  });
  final String name;
  final double height;
  final double? width;
  final bool cover;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(cover ? 24 : 16),
    child: Image.asset(
      'assets/care/$name.webp',
      excludeFromSemantics: true,
      width: width,
      height: height,
      cacheWidth:
          ((width ?? 400) * MediaQuery.devicePixelRatioOf(context).clamp(2, 3))
              .round(),
      fit: cover ? BoxFit.cover : BoxFit.contain,
      filterQuality: FilterQuality.medium,
    ),
  );
}

/// A sample portrait should never be mistaken for the person in a record.
class CareAvatar extends StatelessWidget {
  const CareAvatar(this.name, {super.key, this.radius = 24});
  final String name;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty);
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: AppColors.secondaryContainer,
        foregroundColor: AppColors.secondary,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: FittedBox(
            child: Text(
              words.take(2).map((w) => w.characters.first).join().toUpperCase(),
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(color: AppColors.secondary),
            ),
          ),
        ),
      ),
    );
  }
}

class CareAction extends StatelessWidget {
  const CareAction(
    this.label,
    this.image,
    this.onTap, {
    super.key,
    this.active = false,
    this.large = false,
    this.outlined = false,
    this.choice = false,
  });
  final String label, image;
  final VoidCallback? onTap;
  final bool active, large, outlined, choice;
  @override
  Widget build(BuildContext context) => Semantics(
    selected: active,
    button: true,
    child: Material(
      color: active
          ? AppColors.primaryContainer
          : outlined || choice
          ? Colors.white
          : AppColors.background,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(choice ? 24 : 20),
        side: active
            ? BorderSide(color: AppColors.primary, width: choice ? 1 : 2)
            : outlined || choice
            ? const BorderSide(color: AppColors.outline)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: 12,
            horizontal: choice ? 12 : 8,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: choice
                  ? 112
                  : large
                  ? 148
                  : 104,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CareArt(
                  image,
                  height: choice
                      ? 80
                      : large
                      ? 96
                      : 64,
                  width: choice
                      ? 80
                      : large
                      ? 96
                      : 64,
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style:
                      (large || choice
                              ? Theme.of(context).textTheme.titleMedium
                              : Theme.of(context).textTheme.labelSmall)
                          ?.copyWith(color: AppColors.secondary),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Equal-height tiles can wrap at large system text sizes.
class CareActions extends StatelessWidget {
  const CareActions(this.items, {super.key, this.columns});
  final int? columns;
  final List<Widget> items;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final large = MediaQuery.textScalerOf(context).scale(12) > 14;
      final columns = box.maxWidth < 240
          ? 1
          : box.maxWidth < 310 ||
                large ||
                items.length == 2 ||
                this.columns == 2
          ? 2
          : 3;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i += columns)
            Padding(
              padding: EdgeInsets.only(
                bottom: i + columns < items.length
                    ? (columns == 2 ? 12 : 8)
                    : 0,
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = i; j < i + columns; j++) ...[
                      if (j > i)
                        SizedBox(
                          width: columns == 2
                              ? (items.first is CareAction &&
                                        (items.first as CareAction).large
                                    ? 16
                                    : 12)
                              : 8,
                        ),
                      Expanded(
                        child: j < items.length
                            ? items[j]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// Available height inside the safe area, excluding the fixed bars. Content
/// can grow beyond this when the keyboard opens or text is enlarged.
class CareViewport extends InheritedWidget {
  const CareViewport({super.key, required this.height, required super.child});
  final double height;
  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CareViewport>()?.height ?? 0;
  @override
  bool updateShouldNotify(CareViewport oldWidget) => height != oldWidget.height;
}

class CareStage extends StatelessWidget {
  const CareStage({super.key, required this.child, this.reserved = 0});
  final Widget child;
  final double reserved;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      minHeight: (CareViewport.of(context) - reserved).clamp(
        0.0,
        double.infinity,
      ),
    ),
    child: Center(
      child: SizedBox(width: double.infinity, child: child),
    ),
  );
}

class CareBar extends StatelessWidget {
  const CareBar(
    this.title,
    this.close, {
    super.key,
    this.trailing,
    this.backLabel = 'Back',
    this.center = false,
    this.fullBleed = false,
    this.bottom = 16,
  });
  final String title, backLabel;
  final VoidCallback close;
  final Widget? trailing;
  final bool center, fullBleed;
  final double bottom;
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: fullBleed ? 4 : 0, bottom: bottom),
    child: Column(
      children: [
        Row(
          children: [
            IconButton.filledTonal(
              tooltip: backLabel,
              onPressed: close,
              style: IconButton.styleFrom(
                backgroundColor: center ? Colors.white : AppColors.background,
                side: center
                    ? const BorderSide(color: AppColors.surfaceContainer)
                    : null,
                foregroundColor: AppColors.secondary,
              ),
              icon: const Icon(Icons.arrow_back_rounded, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                textAlign: center ? TextAlign.center : TextAlign.left,
                style: center
                    ? Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppColors.secondary,
                      )
                    : Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            if (trailing != null)
              trailing!
            else if (center)
              const SizedBox(width: 60),
          ],
        ),
        SizedBox(height: fullBleed ? 8 : 12),
        if (fullBleed)
          LayoutBuilder(
            builder: (context, constraints) => FractionallySizedBox(
              widthFactor: 1 + 48 / constraints.maxWidth,
              child: const Divider(height: 1),
            ),
          )
        else
          const Divider(height: 1),
      ],
    ),
  );
}

class CarePanel extends StatelessWidget {
  const CarePanel({
    super.key,
    required this.child,
    this.color = AppColors.background,
    this.padding = 16,
  });
  final Widget child;
  final Color color;
  final double padding;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(24),
    ),
    padding: EdgeInsets.all(padding),
    child: child,
  );
}

class CarePill extends StatelessWidget {
  const CarePill(
    this.label, {
    super.key,
    this.icon,
    this.color = AppColors.secondaryContainer,
    this.ink = AppColors.secondary,
  });
  final IconData? icon;
  final String label;
  final Color color, ink;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(30),
    ),
    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 12),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: ink),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: ink),
          ),
        ),
      ],
    ),
  );
}

class CareTabs<T> extends StatelessWidget {
  const CareTabs(
    this.items,
    this.value,
    this.onChange, {
    super.key,
    this.segmented = false,
  });
  final Map<T, String> items;
  final T value;
  final ValueChanged<T> onChange;
  final bool segmented;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide =
          box.maxWidth / items.length >=
          MediaQuery.textScalerOf(context).scale(102);
      return Container(
        decoration: BoxDecoration(
          color: segmented ? AppColors.background : null,
          borderRadius: BorderRadius.circular(16),
        ),
        padding: EdgeInsets.all(segmented ? 4 : 0),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in items.entries)
              SizedBox(
                width: wide
                    ? (box.maxWidth -
                              8 * (items.length - 1) -
                              (segmented ? 8 : 0)) /
                          items.length
                    : items.length == 4 && box.maxWidth >= 230
                    ? (box.maxWidth - 8) / 2
                    : null,
                child: Semantics(
                  selected: value == item.key,
                  child: TextButton(
                    onPressed: () => onChange(item.key),
                    style: TextButton.styleFrom(
                      shape: segmented
                          ? RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            )
                          : const StadiumBorder(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      backgroundColor: value == item.key
                          ? (segmented ? Colors.white : AppColors.secondary)
                          : AppColors.background,
                      foregroundColor: value == item.key && !segmented
                          ? Colors.white
                          : AppColors.secondary,
                    ),
                    child: Text(item.value, textAlign: TextAlign.center),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class MobilePrefix extends StatelessWidget {
  const MobilePrefix({super.key, this.boxed = false});
  final bool boxed;

  static bool needed(String number) =>
      number.trimLeft().isEmpty || number.trimLeft().startsWith('8');

  @override
  Widget build(BuildContext context) => Container(
    margin: boxed
        ? const EdgeInsets.fromLTRB(1, 1, 16, 1)
        : const EdgeInsets.all(16),
    padding: boxed
        ? const EdgeInsets.symmetric(horizontal: 16, vertical: 15)
        : const EdgeInsets.only(right: 16),
    decoration: BoxDecoration(
      color: boxed ? AppColors.surfaceLow : null,
      borderRadius: boxed
          ? const BorderRadius.horizontal(left: Radius.circular(15))
          : null,
      border: Border(
        right: BorderSide(
          color: boxed ? AppColors.outline : AppColors.surfaceContainer,
        ),
      ),
    ),
    child: Text(
      '+62',
      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
        color: AppColors.secondary,
        fontWeight: boxed ? FontWeight.w600 : null,
      ),
    ),
  );
}

class CareField extends StatelessWidget {
  const CareField(this.label, {super.key, required this.child, this.gap = 4});
  final double gap;
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: Theme.of(
          context,
        ).textTheme.labelLarge?.copyWith(color: AppColors.secondary),
      ),
      SizedBox(height: gap),
      child,
    ],
  );
}
