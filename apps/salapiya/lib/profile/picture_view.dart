import 'package:flutter/material.dart';

import '../design_system/kit/kit.dart';
import '../design_system/theme.dart';
import 'picture_data.dart';

/// A profile's picture in a circle [size] across: the initial (the default),
/// a built-in picture on its tint, or a photo. High contrast outlines the
/// built-in pictures and photos in `text`. It's decoration: the name next to
/// it, or the control around it, says who it is.
class PictureCircle extends StatelessWidget {
  const PictureCircle({
    super.key,
    required this.name,
    this.picture,
    this.size = Space.xxl,
    this.onAccent = false,
  });
  final String name;
  final ProfilePicture? picture;
  final double size;

  /// On the tinted focal card the initial uses `surface`, as `IconBadge`
  /// does.
  final bool onAccent;

  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    final text = Theme.of(context).textTheme;
    final outline = c.highContrast
        ? Border.all(color: c.text, width: Space.xxs)
        : null;
    final Widget drawn = switch (picture) {
      BuiltInPicture(:final icon, :final colour) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: c.pictureFill(colour),
          border: outline,
        ),
        child: Icon(
          builtInIcons[icon],
          size: size * .56,
          color: c.pictureInk(colour),
        ),
      ),
      PhotoPicture(:final png) => Container(
        width: size,
        height: size,
        foregroundDecoration: BoxDecoration(
          shape: BoxShape.circle,
          border: outline,
        ),
        child: ClipOval(
          child: Image.memory(
            png,
            width: size,
            height: size,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            filterQuality: FilterQuality.medium,
          ),
        ),
      ),
      _ => CircleAvatar(
        radius: size / 2,
        backgroundColor: onAccent ? c.surface : c.selection,
        foregroundColor: c.onSelection,
        child: Text(
          name.isEmpty ? '?' : name.characters.first.toUpperCase(),
          style: (size < Space.xxl ? text.labelMedium : text.labelLarge)
              ?.copyWith(color: c.onSelection),
        ),
      ),
    };
    return ExcludeSemantics(child: drawn);
  }
}

/// A picture that changes when it's pressed: the picture with a pencil on
/// its edge, one button ("Change picture"). The profile sheet, This profile
/// and a group's header use it.
class EditablePicture extends StatelessWidget {
  const EditablePicture({
    super.key,
    required this.name,
    required this.picture,
    required this.onTap,
    this.size = Space.xxxl + Space.lg,
    this.pictureKey,
    this.label = 'Change picture',
    this.onAccent = false,
  });
  final String name;
  final ProfilePicture? picture;
  final VoidCallback onTap;
  final double size;
  final Key? pictureKey;
  final String label;
  final bool onAccent;
  @override
  Widget build(BuildContext context) {
    final c = CraftTheme.of(context);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        container: true,
        button: true,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: Pressable(
          onTap: onTap,
          radius: Radii.pill,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              PictureCircle(
                key: pictureKey,
                name: name,
                picture: picture,
                size: size,
                onAccent: onAccent,
              ),
              PositionedDirectional(
                end: 0,
                bottom: 0,
                child: Container(
                  width: Space.xl,
                  height: Space.xl,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.surface,
                    border: Border.all(
                      color: c.highContrast ? c.text : c.divider,
                    ),
                  ),
                  child: Icon(
                    Icons.edit_outlined,
                    size: Space.md + Space.xxs,
                    color: c.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
