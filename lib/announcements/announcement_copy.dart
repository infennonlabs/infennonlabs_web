import 'announcement_item.dart';

/// The ticker's character limits, so any entry can be read whole in the narrowest strip
/// (a 760px window). The hub's validate_announcements.py holds pins to the same numbers.
const int kTickerMaxTitle = 28;

/// Title and note together.
const int kTickerMaxTotal = 42;

/// [note] if it fits beside [title], else nothing: a note is dropped, never cut short.
String tickerNote(String title, String note) =>
    title.length + note.length <= kTickerMaxTotal ? note : '';

/// Every word the home ticker shows, in one place. Game entries use the game's own title;
/// "New game" notes use its card description unless the deploy carried a line.
class AnnouncementCopy {
  static const String stripLabel = "What's new";
  static const String tagNew = 'New';
  static const String tagUpdated = 'Updated';
  static const String tagFeature = 'New feature';
  static const String tagTip = 'Tip';

  static const String pause = 'Pause announcements';
  static const String play = 'Play announcements';
  static const String previous = 'Previous announcement';
  static const String next = 'Next announcement';

  /// Static reminders, always in the feed. Rank 40 puts the Study Plan one ahead of the rest.
  static const List<AnnouncementItem> tips = <AnnouncementItem>[
    AnnouncementItem(
      id: 'tip-study-plan',
      kind: AnnouncementKind.tip,
      title: 'Set a Study Plan',
      note: 'Pick games for the week',
      target: AnnouncementTarget.studyPlan(),
      priority: 40,
    ),
    AnnouncementItem(
      id: 'tip-hints',
      kind: AnnouncementKind.tip,
      title: 'Stuck? Use a hint',
      note: 'No spoilers',
    ),
    AnnouncementItem(
      id: 'tip-grade',
      kind: AnnouncementKind.tip,
      title: 'Pick a grade to find games',
      target: AnnouncementTarget.filter(),
    ),
  ];
}
