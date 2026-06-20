class ReportModel {
  final int reportId;
  final int userId;
  final String speciesReported;
  final String? imageUrl;
  final String condition;
  final String status;
  final double latitude;
  final double longitude;
  final bool isDuplicate;
  final String timestamp;

  ReportModel({
    required this.reportId,
    required this.userId,
    required this.speciesReported,
    this.imageUrl,
    required this.condition,
    required this.status,
    required this.latitude,
    required this.longitude,
    required this.isDuplicate,
    required this.timestamp,
  });

  factory ReportModel.fromJson(Map<String, dynamic> json) {
    return ReportModel(
      reportId: json['report_id'],
      userId: json['user_id'],
      speciesReported: json['species_reported'],
      imageUrl: json['image_url'],
      condition: json['condition'],
      status: json['status'],
      latitude: json['latitude'].toDouble(),
      longitude: json['longitude'].toDouble(),
      isDuplicate: json['is_duplicate'],
      timestamp: json['timestamp'],
    );
  }
}