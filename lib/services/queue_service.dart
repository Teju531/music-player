import 'package:on_audio_query/on_audio_query.dart';

class QueueService {
  final List<SongModel> queue = [];

 void addToQueue(SongModel song) {
  if (queue.length < 10) {
    queue.add(song);
    print("QUEUE SIZE: ${queue.length}");
  }
}

  SongModel? getNextFromQueue() {
    if (queue.isNotEmpty) {
      return queue.removeAt(0);
    }
    return null;
  }

  void clearQueue() {
    queue.clear();
  }
}

// 👇 Create a global instance
final QueueService queueService = QueueService();