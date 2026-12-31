enum TransferDestination {
  downloads('Downloads', 'downloads'),
  desktop('Desktop', 'desktop'),
  clipboard('Clipboard', 'clipboard');

  const TransferDestination(this.label, this.apiValue);
  final String label;
  final String apiValue;
}

enum TransferDirection {
  upload,
  download,
}

enum TransferStatus {
  queued,
  active,
  done,
  failed,
  cancelled,
}

/// File transfer job tracked in the viewer transfer queue.
class TransferItem {
  const TransferItem({
    required this.id,
    required this.name,
    required this.totalBytes,
    this.transferredBytes = 0,
    this.destination = TransferDestination.downloads,
    this.direction = TransferDirection.upload,
    this.status = TransferStatus.queued,
    this.error,
    this.downloadToken,
  });

  final String id;
  final String name;
  final int totalBytes;
  final int transferredBytes;
  final TransferDestination destination;
  final TransferDirection direction;
  final TransferStatus status;
  final String? error;
  final String? downloadToken;

  double get progress =>
      totalBytes > 0 ? (transferredBytes / totalBytes).clamp(0.0, 1.0) : 0.0;

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  TransferItem copyWith({
    String? id,
    String? name,
    int? totalBytes,
    int? transferredBytes,
    TransferDestination? destination,
    TransferDirection? direction,
    TransferStatus? status,
    String? error,
    String? downloadToken,
  }) {
    return TransferItem(
      id: id ?? this.id,
      name: name ?? this.name,
      totalBytes: totalBytes ?? this.totalBytes,
      transferredBytes: transferredBytes ?? this.transferredBytes,
      destination: destination ?? this.destination,
      direction: direction ?? this.direction,
      status: status ?? this.status,
      error: error ?? this.error,
      downloadToken: downloadToken ?? this.downloadToken,
    );
  }
}
