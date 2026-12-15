import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

/// Button looks copied from the scoring screen's run pad, so both screens feel like one app.
const double hzRadius = 16;
RoundedRectangleBorder _shape([double r = hzRadius]) => RoundedRectangleBorder(borderRadius: BorderRadius.circular(r));

/// Plain tappable button: raised surface with a hairline border (the 0-1-2-3 buttons).
ButtonStyle hzNeutral(BuildContext context, {double radius = hzRadius, EdgeInsetsGeometry? padding}) {
  final cs = context.cs;
  return FilledButton.styleFrom(
    backgroundColor: cs.surfaceContainer,
    foregroundColor: cs.onSurface,
    side: BorderSide(color: cs.outlineVariant),
    padding: padding,
    shape: _shape(radius),
  );
}

/// Highlighted: green tint (the 4 and 6 buttons, a selected choice).
ButtonStyle hzAccent(BuildContext context, {double radius = hzRadius, EdgeInsetsGeometry? padding}) {
  final cs = context.cs;
  return FilledButton.styleFrom(
    backgroundColor: cs.primary.withOpacity(0.16),
    foregroundColor: cs.primary,
    side: BorderSide(color: cs.primary.withOpacity(0.6)),
    padding: padding,
    shape: _shape(radius),
  );
}

/// Red tint: WICKET, Go live, Stop.
ButtonStyle hzDanger(BuildContext context, {double radius = hzRadius, EdgeInsetsGeometry? padding}) {
  final cs = context.cs;
  return FilledButton.styleFrom(
    backgroundColor: cs.error.withOpacity(0.16),
    foregroundColor: cs.error,
    side: BorderSide(color: cs.error.withOpacity(0.6)),
    padding: padding,
    shape: _shape(radius),
  );
}

/// Outlined: Undo, Back, Cancel.
ButtonStyle hzOutline(BuildContext context, {double radius = hzRadius, EdgeInsetsGeometry? padding}) {
  final cs = context.cs;
  return OutlinedButton.styleFrom(foregroundColor: cs.onSurface, side: BorderSide(color: cs.outline), padding: padding, shape: _shape(radius));
}
