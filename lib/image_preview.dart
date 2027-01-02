import 'dart:convert';

import 'package:flutter/material.dart';

/// Pratinjau foto layar penuh: cubit untuk zoom, geser untuk pan,
/// ketuk dua kali untuk zoom cepat, tombol unduh di kanan atas.
/// [onDownload] mengembalikan pesan hasil untuk ditampilkan.
class ImagePreviewPage extends StatefulWidget {
  const ImagePreviewPage({
    super.key,
    this.imageUrl,
    this.imageBase64,
    required this.onDownload,
  });

  final String? imageUrl;
  final String? imageBase64;
  final Future<String> Function() onDownload;

  @override
  State<ImagePreviewPage> createState() => _ImagePreviewPageState();
}

class _ImagePreviewPageState extends State<ImagePreviewPage> {
  final _transform = TransformationController();
  bool _downloading = false;

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _toggleZoom(TapDownDetails details) {
    if (_transform.value.getMaxScaleOnAxis() > 1.01) {
      _transform.value = Matrix4.identity();
      return;
    }
    final position = details.localPosition;
    _transform.value = Matrix4.identity()
      ..translateByDouble(-position.dx, -position.dy, 0, 1)
      ..scaleByDouble(2.5, 2.5, 2.5, 1);
  }

  Future<void> _download() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    String message;
    try {
      message = await widget.onDownload();
    } catch (_) {
      message = 'Gambar tidak bisa diunduh. Coba lagi nanti.';
    }
    if (!mounted) return;
    setState(() => _downloading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget image;
    if (widget.imageBase64 != null) {
      image = Image.memory(
        base64Decode(widget.imageBase64!),
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => const Text(
          'Gambar tidak bisa dimuat.',
          style: TextStyle(color: Colors.white),
        ),
      );
    } else {
      image = Image.network(
        widget.imageUrl ?? '',
        fit: BoxFit.contain,
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : const Center(child: CircularProgressIndicator()),
        errorBuilder: (context, error, stackTrace) => const Text(
          'Gambar tidak bisa dimuat.',
          style: TextStyle(color: Colors.white),
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Foto hasil AI'),
        actions: [
          IconButton(
            tooltip: 'Unduh gambar',
            onPressed: _downloading ? null : _download,
            icon: _downloading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_outlined),
          ),
        ],
      ),
      body: GestureDetector(
        onDoubleTapDown: _toggleZoom,
        child: InteractiveViewer(
          transformationController: _transform,
          minScale: 0.5,
          maxScale: 5,
          child: Center(child: image),
        ),
      ),
    );
  }
}
