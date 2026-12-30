import 'dart:convert';

/// Elapsed study time within the current local calendar day.
int studySecondsToday(DateTime started, DateTime deadline, DateTime now) {
  final local = now.toLocal();
  final midnight = DateTime(local.year, local.month, local.day);
  final from = started.isAfter(midnight) ? started : midnight;
  final until = deadline.isBefore(now) ? deadline : now;
  return until.isAfter(from) ? until.difference(from).inSeconds : 0;
}

class StudyQuestion {
  const StudyQuestion({
    required this.id,
    required this.subject,
    required this.topic,
    required this.statement,
    required this.options,
    required this.answer,
    required this.explanation,
    required this.source,
    this.sourceRef = '',
    this.videoUrl = '',
    this.difficulty,
  });

  final int id;
  final String subject;
  final String topic;
  final String statement;
  final List<String> options;
  final int answer;
  final String explanation;
  final String source;
  final String sourceRef;
  final String videoUrl;
  final int? difficulty;

  factory StudyQuestion.fromRow(Map<String, Object?> row) => StudyQuestion(
    id: row['id'] as int,
    subject: row['subject'] as String,
    topic: row['topic'] as String,
    statement: row['statement'] as String,
    options: List<String>.from(
      jsonDecode(row['options_json'] as String) as List,
    ),
    answer: row['answer_index'] as int,
    explanation: (row['explanation'] as String?) ?? '',
    source: row['source'] as String,
    sourceRef: (row['source_ref'] as String?) ?? '',
    videoUrl: (row['video_url'] as String?) ?? '',
    difficulty: row['difficulty'] as int?,
  );
}

class ExamQuestion {
  const ExamQuestion({
    required this.position,
    required this.question,
    required this.correctAnswer,
    this.selected,
    required this.marked,
  });
  final int position;
  final StudyQuestion question;
  final int correctAnswer;
  final int? selected;
  final bool marked;
}

class ExamSession {
  const ExamSession({
    required this.id,
    required this.startedAt,
    required this.deadline,
    required this.status,
    required this.mode,
    required this.items,
  });
  final int id;
  final DateTime startedAt;
  final DateTime deadline;
  final String status;
  final String mode;
  final List<ExamQuestion> items;

  int get answered => items.where((item) => item.selected != null).length;
  Duration get remaining {
    final difference = deadline.difference(DateTime.now());
    return difference.isNegative ? Duration.zero : difference;
  }
}

class ExamSummary {
  const ExamSummary({
    required this.id,
    required this.finishedAt,
    required this.correct,
    required this.wrong,
    required this.blank,
    required this.total,
    required this.usedSeconds,
  });
  final int id;
  final DateTime finishedAt;
  final int correct;
  final int wrong;
  final int blank;
  final int total;
  final int usedSeconds;

  double get percent => total == 0 ? 0 : correct * 100 / total;
}

class OnlineSessionSummary {
  const OnlineSessionSummary({
    required this.id,
    required this.finishedAt,
    required this.correct,
    required this.total,
    required this.usedSeconds,
    this.wrong,
    this.blank,
  });

  final int id;
  final DateTime finishedAt;
  final int correct;
  final int total;
  final int usedSeconds;
  final int? wrong, blank;

  double get percent => total == 0 ? 0 : correct * 100 / total;
}

class StudySlot {
  const StudySlot({
    required this.id,
    required this.week,
    required this.day,
    required this.slot,
    required this.subject,
    required this.topic,
    required this.completedMinutes,
    this.actualDate,
  });
  final int id;
  final int week;
  final int day;
  final int slot;
  final String subject;
  final String topic;
  final int completedMinutes;

  final DateTime? actualDate;
  DateTime get date => actualDate ?? DateTime(2026, 11, 2 + week * 7 + day - 1);
}

/// Counts locally eligible questions for each scheduled subject and topic.
Map<int, int> weeklySlotCounts(
  List<StudySlot> slots,
  List<StudyQuestion> questions, {
  Set<int> used = const {},
  bool repeat = false,
  int difficulty = 0,
}) {
  String normalize(String value) => value.trim().toLowerCase();
  final counts = <(String, String), int>{};
  for (final question in questions) {
    if ((!repeat && used.contains(question.id)) ||
        (difficulty > 0 && question.difficulty != difficulty)) {
      continue;
    }
    final key = (normalize(question.subject), normalize(question.topic));
    counts[key] = (counts[key] ?? 0) + 1;
  }
  return {
    for (final slot in slots)
      slot.id: counts[(normalize(slot.subject), normalize(slot.topic))] ?? 0,
  };
}

class ReviewItem {
  const ReviewItem({
    required this.question,
    required this.stage,
    required this.dueAt,
  });
  final StudyQuestion question;
  final int stage;
  final DateTime? dueAt;
}
