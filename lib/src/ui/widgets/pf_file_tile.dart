import 'dart:io';

import 'package:flutter/material.dart';

import '../../models/document_meta.dart';
import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';
import 'pf_marks.dart';

/// A file tile in the home grid: cover, name, metadata, reading progress.
///
/// The cover shows the real rendered first page once its thumbnail exists and
/// falls back to the spec's diagonal hatch until then — so the grid never has a
/// blank frame, and never blocks on rendering either.
class PfFileTile extends StatelessWidget {
  const PfFileTile({
    super.key,
    required this.document,
    this.thumbnail,
    this.onTap,
    this.onLongPress,
  });

  final DocumentMeta document;

  /// Cached cover image, if one has been rendered.
  final File? thumbnail;

  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final cover = thumbnail;

    return Material(
      color: Nocturne.surfaceRaised,
      borderRadius: Nocturne.borderMd,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        highlightColor: Nocturne.accentWash,
        splashColor: Nocturne.accentWash,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                // The spec's 0.78 — a little wider than a real A4 page, which
                // keeps the two-up grid from getting too tall.
                aspectRatio: 0.78,
                child: ClipRRect(
                  borderRadius: Nocturne.borderSm,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (cover != null)
                        Image.file(
                          cover,
                          fit: BoxFit.cover,
                          alignment: Alignment.topCenter,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) => const PfPageHatch(),
                        )
                      else
                        const PfPageHatch(),
                      Positioned(
                        left: 6,
                        right: 6,
                        bottom: 6,
                        child: PfProgressRule(progress: document.readProgress),
                      ),
                      if (document.isFavorite)
                        const Positioned(
                          top: 5,
                          right: 5,
                          child: Icon(
                            Icons.star_rounded,
                            size: 14,
                            color: Nocturne.accent,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Nocturne.space3),
              Text(
                document.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PdflowType.label.copyWith(fontSize: 12),
              ),
              const SizedBox(height: Nocturne.space1),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      document.tileMeta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: PdflowType.caption.copyWith(
                        fontSize: 10,
                        color: Nocturne.textDisabled,
                      ),
                    ),
                  ),
                  if (document.hasEdits)
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.only(left: Nocturne.space1),
                      decoration: const BoxDecoration(
                        color: Nocturne.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The larger card from the component sheet — kicker, title, description, meta.
///
/// Used for the "Recently added" hero at the top of an empty-ish library.
class PfFileCard extends StatelessWidget {
  const PfFileCard({
    super.key,
    required this.kicker,
    required this.title,
    required this.description,
    required this.meta,
    this.onTap,
  });

  final String kicker;
  final String title;
  final String description;
  final String meta;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Nocturne.surfaceRaised,
    borderRadius: Nocturne.borderMd,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      highlightColor: Nocturne.accentWash,
      splashColor: Nocturne.accentWash,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              kicker.toUpperCase(),
              style: PdflowType.kicker.copyWith(
                fontSize: 10,
                letterSpacing: 1.0, // .1em
                color: Nocturne.accent,
              ),
            ),
            const SizedBox(height: Nocturne.space2),
            Text(title, style: PdflowType.title.copyWith(fontSize: 17)),
            const SizedBox(height: Nocturne.space2),
            Text(
              description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: PdflowType.body.copyWith(
                fontSize: 13,
                color: const Color(0xcce9e9ed), // 80%
              ),
            ),
            const SizedBox(height: Nocturne.space2),
            Text(
              meta,
              style: PdflowType.caption.copyWith(
                color: const Color(0x80e9e9ed), // 50%
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
