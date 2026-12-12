import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../services/genre_icon_service.dart';

class GenreIcon extends StatefulWidget {
  const GenreIcon({
    super.key,
    required this.mediaType,
    required this.genre,
    required this.fallback,
    this.size = 15,
    this.color,
  });

  final String mediaType;
  final String genre;
  final IconData fallback;
  final double size;
  final Color? color;

  @override
  State<GenreIcon> createState() => _GenreIconState();
}

class _GenreIconState extends State<GenreIcon> {
  late Future<String?> _svg;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant GenreIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mediaType != widget.mediaType ||
        oldWidget.genre != widget.genre) {
      _load();
    }
  }

  void _load() {
    _svg = GenreIconService.instance.svgFor(widget.mediaType, widget.genre);
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? IconTheme.of(context).color;
    return SizedBox.square(
      dimension: widget.size,
      child: FutureBuilder<String?>(
        future: _svg,
        builder: (context, snapshot) {
          final svg = snapshot.data;
          if (svg == null) {
            return Icon(widget.fallback, size: widget.size, color: color);
          }
          return SvgPicture.string(
            svg,
            width: widget.size,
            height: widget.size,
            fit: BoxFit.contain,
            colorFilter:
                color == null ? null : ColorFilter.mode(color, BlendMode.srcIn),
            placeholderBuilder: (_) =>
                Icon(widget.fallback, size: widget.size, color: color),
            errorBuilder: (_, __, ___) =>
                Icon(widget.fallback, size: widget.size, color: color),
          );
        },
      ),
    );
  }
}
