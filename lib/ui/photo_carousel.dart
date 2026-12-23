import 'package:flutter/material.dart';

import '../services/photo_service.dart';
import 'widgets.dart';

/// Открывает фото на весь экран. Используется каруселью и миниатюрами материалов.
Future<void> openPhotoViewer(
  BuildContext context,
  List<String> photos,
  int index, {
  String folder = PhotoService.photosDirName,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) =>
        PhotoViewer(photos: photos, initialIndex: index, folder: folder),
  );
}

/// Карусель фотографий изделия/материала с точками и просмотром на весь экран.
class PhotoCarousel extends StatefulWidget {
  final List<String> photos;
  final double height;
  final int? initialIndex;
  final ValueChanged<int>? onRemove;
  final IconData removeIcon;
  final String folder;

  const PhotoCarousel({
    super.key,
    required this.photos,
    this.height = 220,
    this.initialIndex,
    this.onRemove,
    this.removeIcon = Icons.delete_outline,
    this.folder = PhotoService.photosDirName,
  });

  @override
  State<PhotoCarousel> createState() => _PhotoCarouselState();
}

class _PhotoCarouselState extends State<PhotoCarousel> {
  late PageController _controller;
  late int _current;

  @override
  void initState() {
    super.initState();
    _current = widget.initialIndex ?? 0;
    _controller = PageController(initialPage: _current);
  }

  @override
  void didUpdateWidget(covariant PhotoCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.photos.length != oldWidget.photos.length &&
        _current >= widget.photos.length) {
      _current = widget.photos.isEmpty ? 0 : widget.photos.length - 1;
      _controller = PageController(initialPage: _current);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _openFullscreen(int index) {
    openPhotoViewer(context, widget.photos, index, folder: widget.folder);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.photos.isEmpty) {
      final scheme = Theme.of(context).colorScheme;
      return Container(
        height: widget.height,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.add_photo_alternate_outlined,
                size: 44,
                color: scheme.onSurface.withValues(alpha: 0.38),
              ),
              const SizedBox(height: 8),
              Text(
                'Фотографий пока нет',
                style: TextStyle(
                  color: scheme.onSurface.withValues(alpha: 0.62),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: widget.photos.length,
              onPageChanged: (index) => setState(() => _current = index),
              itemBuilder: (context, index) => GestureDetector(
                onTap: () => _openFullscreen(index),
                child: StoredImage(
                  fileName: widget.photos[index],
                  folder: widget.folder,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_current + 1} / ${widget.photos.length}',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
            if (widget.onRemove != null)
              Positioned(
                top: 6,
                left: 6,
                child: CircleAvatar(
                  backgroundColor: Colors.black54,
                  child: IconButton(
                    icon: Icon(widget.removeIcon, color: Colors.redAccent),
                    onPressed: () => widget.onRemove!(_current),
                  ),
                ),
              ),
            Positioned(
              bottom: 10,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(widget.photos.length, (index) {
                  final active = index == _current;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: active ? 18 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: active ? Colors.white : Colors.white54,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PhotoViewer extends StatefulWidget {
  final List<String> photos;
  final int initialIndex;
  final String folder;

  const PhotoViewer({
    super.key,
    required this.photos,
    required this.initialIndex,
    this.folder = PhotoService.photosDirName,
  });

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late final PageController _controller;
  late int _current;

  @override
  void initState() {
    super.initState();
    _current = widget.initialIndex;
    _controller = PageController(initialPage: _current);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      title: Text('${_current + 1} из ${widget.photos.length}'),
      leading: IconButton(
        icon: const Icon(Icons.close),
        onPressed: () => Navigator.pop(context),
      ),
    ),
    body: Stack(
      children: [
        PageView.builder(
          controller: _controller,
          itemCount: widget.photos.length,
          onPageChanged: (index) => setState(() => _current = index),
          itemBuilder: (context, index) => InteractiveViewer(
            minScale: 0.5,
            maxScale: 5,
            child: Center(
              child: StoredImage(
                fileName: widget.photos[index],
                folder: widget.folder,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
        if (widget.photos.length > 1)
          Positioned(
            left: 8,
            top: 0,
            bottom: 0,
            child: Center(
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new),
                  onPressed: () => _controller.previousPage(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                  ),
                ),
              ),
            ),
          ),
        if (widget.photos.length > 1)
          Positioned(
            right: 8,
            top: 0,
            bottom: 0,
            child: Center(
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.arrow_forward_ios),
                  onPressed: () => _controller.nextPage(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOut,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
