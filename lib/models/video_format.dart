/// Format de la vidéo exportée.
enum VideoFormat {
  vertical(
    label: 'TikTok',
    description: 'Vertical 1080×1920 : TikTok, Reels, Shorts.',
    width: 1080,
    height: 1920,
  ),
  landscape(
    label: 'YouTube',
    description: 'Horizontal 1920×1080 : YouTube, jeux vidéo, PC.',
    width: 1920,
    height: 1080,
  );

  const VideoFormat({
    required this.label,
    required this.description,
    required this.width,
    required this.height,
  });

  final String label;
  final String description;
  final int width;
  final int height;

  /// La vidéo source a-t-elle déjà (à 1 % près) la forme de ce format ?
  /// Il n'y a alors rien à recadrer.
  bool matches(double? sourceAspectRatio) {
    if (sourceAspectRatio == null || sourceAspectRatio <= 0) return false;
    final ratio = sourceAspectRatio / (width / height);
    return ratio > 0.99 && ratio < 1.01;
  }
}
