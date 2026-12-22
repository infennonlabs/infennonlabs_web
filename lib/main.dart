import 'dart:async';

import 'package:back_to_top_shared/back_to_top_shared.dart'
    show BackToTopButton;
import 'package:flutter/material.dart';
import 'package:game_settings_shared/game_settings_shared.dart';
import 'package:brand_fonts_shared/brand_fonts_shared.dart';
import 'package:grade_filter_shared/grade_filter_shared.dart';
import 'package:mode_selection_shared/mode_selection_shared.dart';
import 'package:study_plan_bridge_shared/study_plan_bridge_shared.dart';
import 'package:study_plan_shared/study_plan_shared.dart';
import 'package:url_launcher/url_launcher.dart';

import 'announcements/announcement_feed.dart';
import 'announcements/announcement_item.dart';
import 'announcements/announcement_source.dart';
import 'announcements/announcement_ticker.dart';
import 'announcements/pulse_highlight.dart';
import 'brand_theme.dart';
import 'download_banner.dart';
import 'download_banner_store.dart';
import 'grade_filter_store.dart';
import 'home_backdrop.dart';
import 'home_platform.dart';
import 'store_buttons.dart';
import 'project_registry.dart';
import 'study_plan/study_catalog.dart';

export 'brand_theme.dart' show BrandTheme;

const String _appBuildChannel = String.fromEnvironment(
  'APP_BUILD_CHANNEL',
  defaultValue: 'stable',
);

Future<void> _launchUri(Uri uri, {String windowName = '_self'}) async {
  await launchUrl(
    uri,
    mode: LaunchMode.platformDefault,
    webOnlyWindowName: windowName,
  );
}

/// How long a ticker click's ring stays on a store button or banner.
const Duration _kRingTime = Duration(seconds: 4);

/// Width from which the home counts as desktop for the Back to top rule.
const double _desktopToTopWidth = 760;

// Store listings behind the Download badges. An empty URL shows "Coming soon".
const String _playStoreUrl =
    'https://play.google.com/store/apps/details?id=com.infennonlabs.getlearning&hl=en-US';
const String _amazonStoreUrl = 'https://www.amazon.com/dp/B0HRR57R5D';
const String _appStoreUrl =
    'https://apps.apple.com/us/app/lets-get-learning-kids-games/id6835617813';

void main() {
  // A reload shows the download banner again; coming back from a game does not.
  clearBannerDismissalOnReload();
  // If a game's old Back to Home loaded this page inside a Study Plan frame,
  // hand the child back to the plan instead of showing the home in the frame.
  if (StudyPlanBridge.isFramed) StudyPlanBridge.requestExit();
  runApp(const InfennonLabsApp());
}

class InfennonLabsApp extends StatelessWidget {
  const InfennonLabsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Learning Games',
      scrollBehavior: const _NoScrollbarBehavior(),
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: BrandTheme.ocean,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF4FAFF),
        textTheme: BrandFonts.nunitoTextTheme(),
        primaryTextTheme: BrandFonts.nunitoTextTheme(),
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const String _projectBaseUrl = 'https://infennonlabs.com';

  /// Restored from this tab's session, so coming back from a game keeps it.
  GradeFilter? _filter = GradeFilter.fromLabel(readSavedGradeLabel());
  Subject? _subject = Subject.fromLabel(readSavedSubjectLabel());

  /// The Study Plan being put together. Lives only while this page is open.
  final StudyPlanDraft _plan = StudyPlanDraft();

  /// Which device this is, so a phone shows Play Now plus its own store banner.
  final HomePlatform _platform = detectHomePlatform();

  /// Closed (or Download tapped) in this tab; kept across a trip into a game.
  bool _bannerClosed = readBannerDismissed();

  /// Phones only: a known platform gets Play Now only on its tiles.
  bool _phoneLayout(BuildContext context) =>
      MediaQuery.sizeOf(context).width < kPhoneWidth &&
      _platform != HomePlatform.other;

  /// The store behind the banner, or null on a platform without one.
  String? get _bannerUrl => switch (_platform) {
    HomePlatform.android => _playStoreUrl,
    HomePlatform.amazon => _amazonStoreUrl,
    HomePlatform.ios => _appStoreUrl,
    _ => null,
  };

  bool _showBanner(BuildContext context) =>
      // Tablets too: they have no store buttons at the top of the page.
      _platform != HomePlatform.other &&
      !_bannerClosed &&
      !StudyPlanBridge.isFramed &&
      (_bannerUrl?.isNotEmpty ?? false);

  void _closeBanner() {
    saveBannerDismissed();
    setState(() => _bannerClosed = true);
  }

  void _downloadFromBanner() {
    final url = _bannerUrl;
    if (url == null) return;
    _closeBanner();
    unawaited(_launchUri(Uri.parse(url), windowName: '_blank'));
  }

  /// The ticker's entries: tips until the deploy's feed arrives.
  List<AnnouncementItem> _announcements = buildAnnouncements(
    feed: null,
    now: DateTime.now(),
    projects: kProjectRegistry,
  );

  /// Click targets on the page, and which one is pulsing right now.
  final Map<String, GlobalKey> _targetKeys = <String, GlobalKey>{};
  String? _pulse;

  /// Clears the ring a ticker click put on a store button or the banner.
  Timer? _ringTimer;

  GlobalKey _keyFor(String id) => _targetKeys.putIfAbsent(id, GlobalKey.new);

  final ScrollController _scroll = ScrollController();

  /// Marks the About section, so the Back to top button can tell when it is on screen.
  final GlobalKey _aboutKey = GlobalKey();

  /// Whether Back to top shows: on desktop once any part of About is in view; on a
  /// phone, once the page is scrolled more than a screen down (the list is very long).
  final ValueNotifier<bool> _aboutInView = ValueNotifier<bool>(false);

  void _onScroll() {
    final RenderObject? box = _aboutKey.currentContext?.findRenderObject();
    final Size size = MediaQuery.sizeOf(context);
    var inView = false;
    if (size.width < _desktopToTopWidth) {
      inView = _scroll.hasClients && _scroll.offset > size.height;
    } else if (box is RenderBox && box.attached) {
      final double top = box.localToGlobal(Offset.zero).dy;
      inView = top < size.height;
    }
    if (inView != _aboutInView.value) _aboutInView.value = inView;
  }

  void _scrollToTop() {
    _scroll.animateTo(
      0,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _loadAnnouncements();
  }

  Future<void> _loadAnnouncements() async {
    final feed = await fetchAnnouncementFeed();
    if (feed == null || !mounted) return;
    setState(() {
      _announcements = buildAnnouncements(
        feed: feed,
        now: DateTime.now(),
        projects: kProjectRegistry,
      );
    });
  }

  /// Scrolls to what a ticker entry points at and pulses it. A game the current filters hide
  /// is shown first.
  void _goToAnnouncement(AnnouncementTarget target) {
    final String id;
    switch (target.type) {
      case AnnouncementTargetType.studyPlan:
        id = 'studyPlan';
      case AnnouncementTargetType.filter:
        id = 'filter';
      case AnnouncementTargetType.store:
        id = 'store:${target.gameId}';
      case AnnouncementTargetType.game:
        final game = kProjectRegistry
            .where((ProjectEntry e) => e.id == target.gameId)
            .firstOrNull;
        if (game == null) return;
        if (!(gradeRangeMatches(game.gradeRangeLabel ?? 'All', _filter) &&
            subjectMatches(game.subjects, _subject))) {
          _clearFilters();
        }
        id = 'game:${game.id}';
    }
    setState(() {
      _pulse = id;
      // Phones and tablets ring the banner, bringing it back if it was closed.
      if (target.type == AnnouncementTargetType.store &&
          _platform != HomePlatform.other) {
        _bannerClosed = false;
      }
    });
    if (target.type == AnnouncementTargetType.store) {
      _ringTimer?.cancel();
      _ringTimer = Timer(_kRingTime, () => _clearPulse(id));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _keyFor(id).currentContext;
      if (context == null || !context.mounted) return;
      final still = MediaQuery.disableAnimationsOf(context);
      Scrollable.ensureVisible(
        context,
        alignment: 0.25,
        duration: still ? Duration.zero : const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _clearPulse(String id) {
    if (mounted && _pulse == id) setState(() => _pulse = null);
  }

  @override
  void dispose() {
    _ringTimer?.cancel();
    _scroll.dispose();
    _aboutInView.dispose();
    _plan.dispose();
    super.dispose();
  }

  void _prepareStudyPlan() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StudyPlanPage(
          draft: _plan,
          games: studyGames(),
          gameBuilder: studyFrameBuilder,
          backdrop: const HomeBackdrop(),
          initialGrade: _filter,
          initialSubject: _subject,
        ),
      ),
    );
  }

  void _startStudyPlan() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StudyRunnerPage(
          items: _plan.items,
          totalMinutes: _plan.totalMinutes,
          games: studyGames(),
          gameBuilder: studyFrameBuilder,
          onFinished: _plan.clear,
        ),
      ),
    );
  }

  void _setFilter(GradeFilter? value) {
    setState(() => _filter = value);
    saveGradeLabel(value?.label);
  }

  void _setSubject(Subject? value) {
    setState(() => _subject = value);
    saveSubjectLabel(value?.label);
  }

  void _clearFilters() {
    setState(() {
      _filter = null;
      _subject = null;
    });
    saveGradeLabel(null);
    saveSubjectLabel(null);
  }

  /// The title block, with the store buttons for computers: a phone or tablet
  /// has its own store's banner instead.
  Widget _header(BuildContext context) {
    final double width = MediaQuery.sizeOf(context).width;
    if (_platform != HomePlatform.other || width < kPhoneWidth) {
      return const _Header();
    }
    final bool row = width < _desktopToTopWidth;
    final Widget stores = StoreButtons(
      row: row,
      urls: const <HomePlatform, String>{
        HomePlatform.ios: _appStoreUrl,
        HomePlatform.android: _playStoreUrl,
        HomePlatform.amazon: _amazonStoreUrl,
      },
      onOpen: (String url) =>
          unawaited(_launchUri(Uri.parse(url), windowName: '_blank')),
      wrap: (HomePlatform platform, Widget button) {
        final String id = 'store:${platform.name}';
        return KeyedSubtree(
          key: _keyFor(id),
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: _pulse == id
                  ? Border.all(color: kStoreRing, width: 4)
                  : null,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: _pulse == id ? kStoreRingGlow : null,
              ),
              child: button,
            ),
          ),
        );
      },
    );
    if (row) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[const _Header(), const SizedBox(height: 18), stores],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 6),
      child: Row(
        children: <Widget>[
          const Expanded(child: _Header()),
          stores,
        ],
      ),
    );
  }

  /// [child] reachable by a ticker click: keyed for scrolling, outlined while pulsing.
  Widget _pulsing(String id, double radius, Widget child) {
    return KeyedSubtree(
      key: _keyFor(id),
      child: PulseHighlight(
        active: _pulse == id,
        radius: radius,
        onDone: () => _clearPulse(id),
        child: child,
      ),
    );
  }

  Future<void> _openProject(ProjectEntry entry) async {
    final uri = Uri.parse(entry.launchUrl ?? '$_projectBaseUrl/${entry.slug}/');
    await _launchUri(uri);
  }

  @override
  Widget build(BuildContext context) {
    final showBanner = _showBanner(context);
    final phoneLayout = _phoneLayout(context);
    // Room under the page for the banner, so the last rows are not hidden.
    final bannerRoom = kDownloadBannerHeight + kDownloadBannerInset;
    return Scaffold(
      body: Stack(
        children: <Widget>[
          const HomeBackdrop(),
          SafeArea(
            child: ResponsivePage(
              maxWidth: 1180,
              child: SingleChildScrollView(
                controller: _scroll,
                padding: EdgeInsets.only(
                  bottom: showBanner ? 40 + bannerRoom : 40,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _header(context),
                    SizedBox(height: Responsive.spacing(context, 3)),
                    // Desktop only for now.
                    if (MediaQuery.sizeOf(context).width >= 760) ...<Widget>[
                      AnnouncementTicker(
                        items: <AnnouncementItem>[
                          // A device only lists its own store.
                          for (final AnnouncementItem item in _announcements)
                            if (_platform == HomePlatform.other ||
                                item.target?.type !=
                                    AnnouncementTargetType.store ||
                                item.target?.gameId == _platform.name)
                              item,
                        ],
                        onSelect: _goToAnnouncement,
                      ),
                      const SizedBox(height: 16),
                    ],
                    LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints c) {
                        final filterBar = _pulsing(
                          'filter',
                          18,
                          _GradeFilterBar(
                            selected: _filter,
                            onChanged: _setFilter,
                            subject: _subject,
                            onSubjectChanged: _setSubject,
                            onClear: _clearFilters,
                            projects: kProjectRegistry,
                          ),
                        );
                        final planCard = _pulsing(
                          'studyPlan',
                          24,
                          StudyPlanCard(
                            showProgressReport: true,
                            draft: _plan,
                            onPrepare: _prepareStudyPlan,
                            onStart: _startStudyPlan,
                          ),
                        );
                        if (c.maxWidth < 900) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              planCard,
                              const SizedBox(height: 14),
                              filterBar,
                            ],
                          );
                        }
                        // The card keeps its own height; stretching it to the
                        // filters left a blank area under its button.
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(flex: 3, child: filterBar),
                            const SizedBox(width: 16),
                            Expanded(flex: 2, child: planCard),
                          ],
                        );
                      },
                    ),
                    _ProjectSection(
                      projects: kProjectRegistry,
                      filter: _filter,
                      subject: _subject,
                      onClear: _clearFilters,
                      onTap: _openProject,
                      playNowOnly:
                          phoneLayout || _platform == HomePlatform.amazon,
                      wrapCard: (ProjectEntry entry, Widget card) =>
                          _pulsing('game:${entry.id}', 28, card),
                    ),
                    SizedBox(height: Responsive.spacing(context, 3)),
                    KeyedSubtree(key: _aboutKey, child: const _AboutSection()),
                    SizedBox(height: Responsive.spacing(context, 3)),
                    const _ContactSection(),
                    SizedBox(height: Responsive.spacing(context, 1.5)),
                    const _LegalLinks(),
                  ],
                ),
              ),
            ),
          ),
          if (showBanner)
            Positioned(
              left: 12,
              right: 12,
              bottom: kDownloadBannerInset,
              child: SafeArea(
                top: false,
                // Capped so it does not stretch across an iPad.
                child: Center(
                  heightFactor: 1,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: DownloadBanner(
                      highlight: _pulse?.startsWith('store:') ?? false,
                      platform: _platform,
                      onDownload: _downloadFromBanner,
                      onClose: _closeBanner,
                    ),
                  ),
                ),
              ),
            ),
          // Desktop: once About is on screen. Phone: once scrolled past one screen.
          ValueListenableBuilder<bool>(
            valueListenable: _aboutInView,
            builder: (BuildContext context, bool inView, _) {
              return BackToTopButton(
                key: const ValueKey<String>('home-to-top'),
                visible: inView,
                onPressed: _scrollToTop,
                // Sits above the banner while it is showing.
                bottomInset: showBanner ? bannerRoom + 4 : 16,
              );
            },
          ),
        ],
      ),
    );
  }
}

double projectCardAspectRatioForWidth(double width) {
  final columns = width >= 1120
      ? 3
      : width >= 720
      ? 2
      : 1;

  if (columns == 1) {
    final normalized = ((width - 320) / 200).clamp(0.0, 1.0);
    // Under 600 the four platform badges stack 2x2, which needs a taller card.
    final base = width < 600 ? 1.06 : 1.28;
    return base + (normalized * 0.12);
  }

  if (columns == 2) {
    final normalized = ((width - 720) / 360).clamp(0.0, 1.0);
    return 1.28 + (normalized * 0.10);
  }

  final normalized = ((width - 1120) / 320).clamp(0.0, 1.0);
  return 1.36 + (normalized * 0.08);
}

class _NoScrollbarBehavior extends MaterialScrollBehavior {
  const _NoScrollbarBehavior();

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isCompact = width < 760;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(height: Responsive.spacing(context, 0.75)),
        Text(
          'Learning Games',
          style: TextStyle(
            color: BrandTheme.ocean.withValues(alpha: 0.9),
            fontSize: isCompact ? 12 : 13,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.4,
          ),
        ),
        SizedBox(height: Responsive.spacing(context, 0.9)),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Flexible(
                child: Text(
                  'InfennonLabs',
                  style: TextStyle(
                    fontFamily: BrandFonts.fredokaStyle().fontFamily,
                    fontSize: isCompact ? 38 : 58,
                    height: 0.96,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                    color: BrandTheme.ink,
                  ),
                ),
              ),
              SizedBox(width: isCompact ? 10 : 16),
              Image.asset(
                'assets/images/infennon_logo.png',
                width: isCompact ? 56 : 88,
                height: isCompact ? 56 : 88,
                semanticLabel: 'InfennonLabs logo',
              ),
            ],
          ),
        ),
        SizedBox(height: Responsive.spacing(context, 0.7)),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Text(
            'Early learning tools for the developing child PreK-5th grades',
            style: TextStyle(
              fontSize: isCompact ? 16 : 18,
              height: 1.45,
              color: const Color(0xFF445062),
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _StaggeredReveal extends StatelessWidget {
  const _StaggeredReveal({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 360 + (index * 80)),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (BuildContext context, double value, Widget? childWidget) {
        final eased = Curves.easeOut.transform(value);
        return Opacity(
          opacity: eased,
          child: Transform.translate(
            offset: Offset(0, (1 - eased) * 20),
            child: childWidget,
          ),
        );
      },
    );
  }
}

/// Grade and subject buttons for the home, with a note and a reset while
/// either is chosen.
class _GradeFilterBar extends StatelessWidget {
  const _GradeFilterBar({
    required this.selected,
    required this.onChanged,
    required this.subject,
    required this.onSubjectChanged,
    required this.onClear,
    required this.projects,
  });

  final GradeFilter? selected;
  final ValueChanged<GradeFilter?> onChanged;
  final Subject? subject;
  final ValueChanged<Subject?> onSubjectChanged;
  final VoidCallback onClear;
  final List<ProjectEntry> projects;

  /// Live games under [subject] for the chosen grade, for the chip's count.
  int _count(Subject subject) => projects
      .where(
        (ProjectEntry e) =>
            !e.isPlaceholder &&
            gradeRangeMatches(e.gradeRangeLabel ?? 'All', selected) &&
            subjectMatches(e.subjects, subject),
      )
      .length;

  String _note(GradeFilter? grade, Subject? subject) {
    if (grade != null && subject != null) {
      return 'Showing ${subject.label} games for ${grade.label}. Show all';
    }
    if (subject != null) return 'Showing ${subject.label} games. Show all';
    return 'Showing games for ${grade!.label}. Show all';
  }

  @override
  Widget build(BuildContext context) {
    final current = selected;
    // No panel of its own: the title and buttons sit on the page background.
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 4, 2, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            header: true,
            child: const Text(
              'Filters',
              style: TextStyle(
                color: BrandTheme.ink,
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (MediaQuery.sizeOf(context).width < kCompactFilterWidth)
            CompactFilterBar(
              accent: BrandTheme.ocean,
              ink: BrandTheme.ink,
              grade: current,
              onGradeChanged: onChanged,
              subject: subject,
              onSubjectChanged: onSubjectChanged,
              subjectCount: _count,
            )
          else ...<Widget>[
            _row('Grade', <Widget>[
              for (final grade in GradeFilter.values)
                ChoiceChip(
                  key: ValueKey<String>('filter-${grade.label}'),
                  label: Text(grade.label),
                  selected: current == grade,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  // White buttons with a soft border read clearly on the
                  // page background; the chosen grade fills in.
                  backgroundColor: Colors.white,
                  selectedColor: BrandTheme.ocean,
                  elevation: 0,
                  pressElevation: 0,
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: current == grade
                          ? BrandTheme.ocean
                          : const Color(0xFF9FB2C4),
                      width: 1.5,
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  labelStyle: TextStyle(
                    color: current == grade ? Colors.white : BrandTheme.ink,
                    fontWeight: FontWeight.w700,
                  ),
                  // Tapping the selected grade again shows every game.
                  onSelected: (_) => onChanged(current == grade ? null : grade),
                ),
            ]),
            const SizedBox(height: 8),
            _row('Subject', <Widget>[
              for (final Subject s in Subject.values)
                _subjectChip(s, _count(s)),
            ]),
          ],
          if (current != null || subject != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const ValueKey<String>('filter-reset'),
                onPressed: onClear,
                child: Text(_note(current, subject)),
              ),
            ),
        ],
      ),
    );
  }

  /// A filter's name inline with its chips, so the block stays short.
  Widget _row(String label, List<Widget> chips) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 72,
          // As tall as a chip, so the name sits level with the first row.
          height: 32,
          alignment: Alignment.centerLeft,
          child: Text(
            label,
            style: const TextStyle(
              color: BrandTheme.ink,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(child: Wrap(spacing: 8, runSpacing: 6, children: chips)),
      ],
    );
  }

  Widget _subjectChip(Subject s, int count) {
    final isSelected = subject == s;
    // A subject with no game for the chosen grade is dimmed, but stays
    // tappable so the empty message can explain.
    final dimmed = count == 0 && !isSelected;
    return Opacity(
      opacity: dimmed ? 0.45 : 1,
      child: ChoiceChip(
        key: ValueKey<String>('subject-${s.label}'),
        label: Text('${s.label}  $count'),
        selected: isSelected,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: Colors.white,
        selectedColor: BrandTheme.ocean,
        elevation: 0,
        pressElevation: 0,
        shape: StadiumBorder(
          side: BorderSide(
            color: isSelected ? BrandTheme.ocean : const Color(0xFF9FB2C4),
            width: 1.5,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        labelStyle: TextStyle(
          color: isSelected ? Colors.white : BrandTheme.ink,
          fontWeight: FontWeight.w700,
        ),
        // Tapping the selected subject again shows every subject.
        onSelected: (_) => onSubjectChanged(isSelected ? null : s),
      ),
    );
  }
}

class _ProjectSection extends StatelessWidget {
  const _ProjectSection({
    required this.projects,
    required this.filter,
    required this.subject,
    required this.onClear,
    required this.onTap,
    required this.wrapCard,
    this.playNowOnly = false,
  });

  /// Phones: one column of content-sized cards that show only Play Now.
  final bool playNowOnly;

  final List<ProjectEntry> projects;
  final GradeFilter? filter;
  final Subject? subject;
  final VoidCallback onClear;
  final ValueChanged<ProjectEntry> onTap;

  /// Wraps a live game's card (the home uses it to make cards reachable from the ticker).
  final Widget Function(ProjectEntry entry, Widget card) wrapCard;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 1120
        ? 3
        : width >= 720
        ? 2
        : 1;
    final liveProjects = projects
        .where((ProjectEntry entry) => !entry.isPlaceholder)
        .where(_isVisibleOnCurrentChannel)
        .where(
          (ProjectEntry entry) =>
              gradeRangeMatches(entry.gradeRangeLabel ?? 'All', filter) &&
              subjectMatches(entry.subjects, subject),
        )
        .toList();
    final aspectRatio = projectCardAspectRatioForWidth(width);

    int byAge(ProjectEntry a, ProjectEntry b) =>
        (a.ageOrder ?? 999).compareTo(b.ageOrder ?? 999);

    // Holiday games (always grade "All") get their own section, shown last
    // and not repeated in a grade band. Coming-soon holiday tiles follow the
    // live ones (ageOrder is higher); they are never counted or launchable.
    final holidayGames =
        <ProjectEntry>[
              ...liveProjects,
              ...projects.where(
                (ProjectEntry entry) =>
                    entry.isPlaceholder &&
                    isHolidayGame(entry.subjects) &&
                    subjectMatches(entry.subjects, subject),
              ),
            ]
            .where((ProjectEntry entry) => isHolidayGame(entry.subjects))
            .toList()
          ..sort(byAge);

    // Bands in display order; a band with no matching game is left out.
    final bands = <HomeBand, List<ProjectEntry>>{
      for (final band in HomeBand.values)
        band:
            liveProjects
                .where(
                  (ProjectEntry entry) =>
                      !isHolidayGame(entry.subjects) &&
                      (entry.band ?? HomeBand.everyone) == band,
                )
                .toList()
              ..sort(byAge),
    }..removeWhere((HomeBand _, List<ProjectEntry> list) => list.isEmpty);

    // Heading and games per section, in display order: the grade bands, then
    // Holidays last. The unfiltered page's "coming soon" tiles close the last
    // grade band, not the Holidays section.
    final sections = <_HomeSection>[
      for (final band in bands.keys)
        _HomeSection(
          label: band.label,
          accent: band.accent,
          entries: bands[band]!,
          isLast: band == bands.keys.last,
        ),
      if (holidayGames.isNotEmpty)
        _HomeSection(
          label: 'Holidays',
          accent: _holidayAccent,
          entries: holidayGames,
          isLast: false,
        ),
    ];

    if (sections.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 28),
        child: Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(
              subject == null
                  ? 'No games for this grade yet.'
                  : 'No games match this grade and subject yet.',
              style: const TextStyle(
                color: BrandTheme.ink,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (subject != null)
              TextButton(
                key: const ValueKey<String>('filter-clear-empty'),
                onPressed: onClear,
                child: const Text('Clear filters'),
              ),
          ],
        ),
      );
    }

    // The unfiltered page still ends with "coming soon" tiles that fill the
    // last row; they are left out while a grade or subject is chosen.
    var paletteIndex = 0;
    var revealIndex = 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        for (final section in sections) ...<Widget>[
          _BandHeading(
            label: section.label,
            accent: section.accent,
            count: section.entries.length,
          ),
          Builder(
            builder: (BuildContext context) {
              final entries = section.entries;
              final displayProjects = <ProjectEntry>[
                ...entries,
                if (filter == null && subject == null && section.isLast)
                  ..._comingSoonEntries(entries.length, columns),
              ];
              final startPalette = paletteIndex;
              final startReveal = revealIndex;
              paletteIndex += displayProjects.length;
              revealIndex += displayProjects.length;
              Widget cardAt(int index) {
                final entry = displayProjects[index];
                final palette = ModePalettes.byIndex(startPalette + index);
                final card = _ProjectCard(
                  entry: entry,
                  palette: palette,
                  playNowOnly: playNowOnly,
                  onTap: entry.isPlaceholder ? null : () => onTap(entry),
                );
                return _StaggeredReveal(
                  index: startReveal + index,
                  child: entry.isPlaceholder ? card : wrapCard(entry, card),
                );
              }

              // Compact cards on a tablet sit in columns, not one wide strip.
              if (playNowOnly && width >= kPhoneWidth) {
                return GridView.builder(
                  itemCount: displayProjects.length,
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 14),
                  clipBehavior: Clip.none,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: width >= 900 ? 3 : 2,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    mainAxisExtent: MediaQuery.textScalerOf(context).scale(244),
                  ),
                  itemBuilder: (BuildContext context, int i) => cardAt(i),
                );
              }
              if (playNowOnly) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (var i = 0; i < displayProjects.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: cardAt(i),
                      ),
                  ],
                );
              }
              return GridView.builder(
                itemCount: displayProjects.length,
                shrinkWrap: true,
                clipBehavior: Clip.none,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: aspectRatio,
                ),
                itemBuilder: (BuildContext context, int index) => cardAt(index),
              );
            },
          ),
        ],
      ],
    );
  }

  List<ProjectEntry> _comingSoonEntries(int liveCount, int columns) {
    final remainder = liveCount % columns;
    final placeholderCount = remainder == 0 ? columns : columns - remainder;
    return <ProjectEntry>[
      for (var i = 0; i < placeholderCount; i++)
        ProjectEntry(
          id: '__coming_soon_$i',
          title: 'Coming Soon',
          description:
              'New learning games are on the way. Check back for future launches.',
          slug: '__coming-soon-$i',
          icon: Icons.auto_awesome,
          isPlaceholder: true,
        ),
    ];
  }

  bool _isVisibleOnCurrentChannel(ProjectEntry entry) {
    if (entry.channelPolicy == 'dev') {
      return _appBuildChannel == 'dev';
    }
    return true;
  }
}

const Color _holidayAccent = Color(0xFFD9622B);

/// One headed group of cards on the home page.
class _HomeSection {
  const _HomeSection({
    required this.label,
    required this.accent,
    required this.entries,
    required this.isLast,
  });

  final String label;
  final Color accent;
  final List<ProjectEntry> entries;
  final bool isLast;
}

class _BandHeading extends StatelessWidget {
  const _BandHeading({
    required this.label,
    required this.accent,
    required this.count,
  });

  final String label;
  final Color accent;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 30, bottom: 14),
      child: Row(
        children: <Widget>[
          Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Semantics(
              header: true,
              child: Text(
                label,
                style: const TextStyle(
                  color: BrandTheme.ink,
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            count == 1 ? '1 game' : '$count games',
            style: const TextStyle(
              color: Color(0xFF5A6878),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.entry,
    required this.palette,
    required this.onTap,
    this.playNowOnly = false,
  });

  final ProjectEntry entry;
  final ModePalette palette;
  final VoidCallback? onTap;

  /// Phone layout: only the Play Now button, and the card is as tall as its content.
  final bool playNowOnly;

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 420;
    final descriptionStyle = TextStyle(
      color: palette.foreground.withValues(alpha: 0.92),
      fontSize: isCompact ? 13.5 : 15.5,
      height: 1.35,
      fontWeight: FontWeight.w500,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[palette.start, palette.end],
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: palette.start.withValues(alpha: 0.24),
            blurRadius: 24,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(28),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final horizontalPadding = isCompact ? 16.0 : 20.0;
              final verticalPadding = isCompact ? 12.0 : 18.0;
              final titleStyle = TextStyle(
                color: palette.foreground,
                fontSize: isCompact ? 20 : 24,
                fontWeight: FontWeight.w900,
                height: 1.05,
              );

              return Padding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  verticalPadding,
                  horizontalPadding,
                  isCompact ? 12 : 18,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.start,
                  mainAxisSize: playNowOnly
                      ? MainAxisSize.min
                      : MainAxisSize.max,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        Container(
                          width: isCompact ? 44 : 52,
                          height: isCompact ? 44 : 52,
                          decoration: BoxDecoration(
                            color: palette.effectiveIconBackground,
                            borderRadius: BorderRadius.circular(
                              isCompact ? 14 : 16,
                            ),
                          ),
                          child: Icon(
                            entry.icon,
                            color: palette.foreground,
                            size: isCompact ? 26 : 30,
                          ),
                        ),
                        if (!entry.isPlaceholder &&
                            entry.gradeRangeLabel != null) ...<Widget>[
                          SizedBox(width: isCompact ? 8 : 10),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: isCompact ? 10 : 12,
                                  vertical: isCompact ? 5 : 6,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  entry.gradeRangeLabel!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: const Color(0xFF1E293B),
                                    fontWeight: FontWeight.w900,
                                    fontSize: isCompact ? 12 : 13,
                                    height: 1,
                                    letterSpacing: 0.1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (entry.isPlaceholder ||
                            entry.gradeRangeLabel == null)
                          const Spacer(),
                        if (!entry.isPlaceholder)
                          Icon(
                            Icons.arrow_forward_rounded,
                            color: palette.foreground.withValues(alpha: 0.9),
                            size: isCompact ? 18 : 20,
                          ),
                      ],
                    ),
                    SizedBox(height: isCompact ? 12 : 18),
                    Text(entry.title, style: titleStyle),
                    if (entry.isPlaceholder &&
                        !entry.id.startsWith('__coming_soon')) ...<Widget>[
                      SizedBox(height: isCompact ? 8 : 10),
                      // Holiday placeholders cannot be played or downloaded, so
                      // they say so under the name instead of showing store
                      // badges. The generic filler tile's title already says it.
                      Container(
                        key: const ValueKey<String>('coming-soon-pill'),
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 12 : 14,
                          vertical: isCompact ? 5 : 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'Coming Soon',
                          style: TextStyle(
                            color: const Color(0xFF1E293B),
                            fontWeight: FontWeight.w900,
                            fontSize: isCompact ? 13 : 14,
                            height: 1,
                          ),
                        ),
                      ),
                    ],
                    SizedBox(height: isCompact ? 5 : 10),
                    Text(entry.description, style: descriptionStyle),
                    if (playNowOnly)
                      const SizedBox(height: 12)
                    else
                      const Spacer(),
                    if (!entry.isPlaceholder)
                      LayoutBuilder(
                        builder:
                            (BuildContext context, BoxConstraints constraints) {
                              final badgeGap = isCompact ? 8.0 : 10.0;
                              // Phones stack the four badges as a 2x2 square.
                              final stacked =
                                  MediaQuery.sizeOf(context).width < 600;
                              final columns = stacked ? 2 : 4;
                              final badgeWidth =
                                  (constraints.maxWidth -
                                      (badgeGap * (columns - 1))) /
                                  columns;
                              final badgeHeight = stacked
                                  ? 56.0
                                  : badgeWidth.clamp(38.0, 54.0);
                              final iconSize = stacked
                                  ? 24.0
                                  : (badgeHeight * 0.44).clamp(16.0, 22.0);

                              Widget badge({
                                IconData? icon,
                                String? imageAsset,
                                required String label,
                                bool comingSoon = false,
                                String actionLabel = 'Play Now',
                                String? storeUrl,
                              }) => _PlatformBadge(
                                icon: icon,
                                imageAsset: imageAsset,
                                label: label,
                                foreground: palette.foreground,
                                background: palette.effectiveIconBackground,
                                height: badgeHeight,
                                iconSize: iconSize,
                                comingSoon: comingSoon,
                                actionLabel: actionLabel,
                                storeUrl: storeUrl,
                              );

                              final badges = <Widget>[
                                badge(
                                  icon: Icons.desktop_windows_rounded,
                                  label: 'Desktop/Web',
                                  comingSoon: entry.isPlaceholder,
                                ),
                                badge(
                                  icon: Icons.apple,
                                  label: 'iOS',
                                  actionLabel: 'Download',
                                  storeUrl: _appStoreUrl,
                                ),
                                badge(
                                  icon: Icons.android_rounded,
                                  label: 'Android',
                                  actionLabel: 'Download',
                                  storeUrl: _playStoreUrl,
                                ),
                                badge(
                                  imageAsset: 'assets/images/amazon_apps.png',
                                  label: 'Amazon Appstore',
                                  comingSoon: _amazonStoreUrl.isEmpty,
                                  actionLabel: 'Download',
                                  storeUrl: _amazonStoreUrl.isEmpty
                                      ? null
                                      : _amazonStoreUrl,
                                ),
                              ];

                              Widget row(List<Widget> items) => Row(
                                children: <Widget>[
                                  for (
                                    var i = 0;
                                    i < items.length;
                                    i++
                                  ) ...<Widget>[
                                    if (i > 0) SizedBox(width: badgeGap),
                                    Expanded(child: items[i]),
                                  ],
                                ],
                              );

                              if (playNowOnly) {
                                return _PlatformBadge(
                                  icon: Icons.desktop_windows_rounded,
                                  label: 'Desktop/Web',
                                  foreground: palette.foreground,
                                  background: palette.effectiveIconBackground,
                                  height: 48,
                                  iconSize: 20,
                                  comingSoon: entry.isPlaceholder,
                                  wide: true,
                                );
                              }
                              if (!stacked) return row(badges);
                              return Column(
                                children: <Widget>[
                                  row(badges.sublist(0, 2)),
                                  SizedBox(height: badgeGap),
                                  row(badges.sublist(2)),
                                ],
                              );
                            },
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PlatformBadge extends StatelessWidget {
  const _PlatformBadge({
    this.icon,
    this.imageAsset,
    required this.label,
    required this.foreground,
    required this.background,
    required this.height,
    required this.iconSize,
    required this.comingSoon,
    this.actionLabel = 'Play Now',
    this.storeUrl,
    this.wide = false,
  });

  /// One full-width button: the glyph and label side by side at a readable size.
  final bool wide;
  final String actionLabel;
  final String? storeUrl;
  final IconData? icon;
  final String? imageAsset;
  final String label;
  final Color foreground;
  final Color background;
  final double height;
  final double iconSize;
  final bool comingSoon;

  /// The platform glyph: a Material icon, or the store's logo drawn in the badge colour.
  Widget _glyph(Color color) {
    final asset = imageAsset;
    if (asset == null) return Icon(icon, size: iconSize, color: color);
    // The store's logo as a one-colour glyph, so it matches the Material icons.
    return Image.asset(
      asset,
      height: iconSize * 0.95,
      fit: BoxFit.contain,
      color: color,
      colorBlendMode: BlendMode.srcIn,
    );
  }

  @override
  Widget build(BuildContext context) {
    final mutedForeground = Colors.white.withValues(alpha: 0.62);
    final badgeForeground = comingSoon
        ? mutedForeground
        : foreground.withValues(alpha: 0.92);
    final badgeBackground = comingSoon
        ? const Color(0xFFF1F4F8)
        : background.withValues(alpha: 0.18);

    final url = storeUrl;
    final badge = SizedBox(
      height: height,
      child: Container(
        decoration: BoxDecoration(
          color: badgeBackground,
          borderRadius: BorderRadius.circular(
            comingSoon ? height * 0.22 : height * 0.36,
          ),
          border: Border.all(
            color: comingSoon
                ? const Color(0xFFD7DEE8)
                : foreground.withValues(alpha: 0.16),
          ),
        ),
        child: wide
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  _glyph(
                    comingSoon ? const Color(0xFF738091) : badgeForeground,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    comingSoon ? 'Coming soon' : actionLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: comingSoon
                          ? const Color(0xFF738091)
                          : badgeForeground,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      height: 1,
                    ),
                  ),
                ],
              )
            : comingSoon
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  _glyph(const Color(0xFF738091)),
                  SizedBox(height: height * 0.08),
                  Text(
                    'Coming soon',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: const Color(0xFF738091),
                      fontSize: height * 0.18,
                      fontWeight: FontWeight.w800,
                      height: 1,
                    ),
                  ),
                ],
              )
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  _glyph(badgeForeground),
                  const SizedBox(height: 2),
                  Text(
                    actionLabel,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: badgeForeground,
                      fontSize: height * 0.18,
                      fontWeight: FontWeight.w800,
                      height: 1,
                    ),
                  ),
                ],
              ),
      ),
    );
    return Tooltip(
      message: comingSoon
          ? '$label coming soon'
          : url == null
          ? label
          : 'Download on $label',
      child: url == null
          ? badge
          : MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _launchUri(Uri.parse(url), windowName: '_blank'),
                child: badge,
              ),
            ),
    );
  }
}

class _ContactSection extends StatelessWidget {
  const _ContactSection();

  Future<void> _openEmail(
    BuildContext context,
    String to,
    String subject,
  ) async {
    if (!await showParentalGate(
      context,
      destination: ParentalGateDestination.contact,
    )) {
      return;
    }
    final uri = Uri(
      scheme: 'mailto',
      path: to,
      queryParameters: <String, String>{'subject': subject},
    );
    await _launchUri(uri);
  }

  Future<void> _openDonate(BuildContext context) async {
    if (!await showParentalGate(
      context,
      destination: ParentalGateDestination.donate,
    )) {
      return;
    }
    await _launchUri(Uri.parse('https://gofund.me/5b62c3b83'));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: BrandTheme.ink,
        borderRadius: BorderRadius.circular(28),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x40112537),
            blurRadius: 26,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const _SectionLabel(
            title: 'Contact',
            subtitle: '',
            titleColor: Colors.white,
            subtitleColor: Color(0xFFD3D9E3),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              const gap = 12.0;
              final isCompact = constraints.maxWidth < 760;
              final columns = isCompact ? 1 : 2;
              final chipWidth =
                  (constraints.maxWidth - (gap * (columns - 1))) / columns;

              Widget chip(
                IconData icon,
                String label,
                String value,
                VoidCallback? onTap,
              ) {
                return SizedBox(
                  width: chipWidth,
                  child: _ContactChip(
                    icon: icon,
                    label: label,
                    value: value,
                    onTap: onTap,
                  ),
                );
              }

              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: <Widget>[
                  chip(
                    Icons.email_outlined,
                    'General',
                    'contact@infennonlabs.com',
                    () => _openEmail(
                      context,
                      'contact@infennonlabs.com',
                      'Infennon Labs Inquiry',
                    ),
                  ),
                  chip(
                    Icons.campaign_outlined,
                    'Partnerships',
                    'partners@infennonlabs.com',
                    () => _openEmail(
                      context,
                      'partners@infennonlabs.com',
                      'Partnership Request',
                    ),
                  ),
                  chip(
                    Icons.support_agent_outlined,
                    'Support',
                    'support@infennonlabs.com',
                    () => _openEmail(
                      context,
                      'support@infennonlabs.com',
                      'Support Request',
                    ),
                  ),
                  chip(
                    Icons.volunteer_activism_outlined,
                    'Donate Here:',
                    'GoFundMe',
                    () => _openDonate(context),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _AboutSection extends StatelessWidget {
  const _AboutSection();

  @override
  Widget build(BuildContext context) {
    final isCompact = MediaQuery.sizeOf(context).width < 760;

    return Container(
      padding: EdgeInsets.all(isCompact ? 20 : 26),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFDDE7F2)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x24112537),
            blurRadius: 22,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'About',
            style: TextStyle(
              color: BrandTheme.ink,
              fontSize: isCompact ? 24 : 28,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.4,
            ),
          ),
          SizedBox(height: isCompact ? 10 : 12),
          Text(
            AboutContent.mission,
            style: TextStyle(
              fontSize: isCompact ? 15 : 17,
              height: 1.55,
              color: const Color(0xFF334155),
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: isCompact ? 12 : 16),
          Text(
            AboutContent.specialThanks,
            style: TextStyle(
              fontSize: isCompact ? 15 : 17,
              height: 1.55,
              color: const Color(0xFF334155),
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactChip extends StatelessWidget {
  const _ContactChip({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Ink(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: disabled ? 0.05 : 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Colors.white.withValues(alpha: disabled ? 0.08 : 0.12),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.max,
          mainAxisAlignment: MainAxisAlignment.start,
          children: <Widget>[
            Icon(
              icon,
              size: 18,
              color: Colors.white.withValues(alpha: disabled ? 0.7 : 1),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 3,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: disabled ? 0.76 : 1),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 5,
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: const Color(
                    0xFFD4DCEA,
                  ).withValues(alpha: disabled ? 0.82 : 1),
                  fontWeight: FontWeight.w500,
                  fontSize: 12.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({
    required this.title,
    this.subtitle = '',
    this.titleColor = const Color(0xFF111827),
    this.subtitleColor = const Color(0xFF4B5563),
  });

  final String title;
  final String subtitle;
  final Color titleColor;
  final Color subtitleColor;

  @override
  Widget build(BuildContext context) {
    final hasSubtitle = subtitle.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          title,
          style: TextStyle(
            color: titleColor,
            fontSize: 24,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.5,
          ),
        ),
        if (hasSubtitle) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: TextStyle(
              color: subtitleColor,
              fontSize: 15.5,
              height: 1.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}

class _LegalLinks extends StatelessWidget {
  const _LegalLinks();

  @override
  Widget build(BuildContext context) {
    const dividerColor = Color(0xFF98A2B3);
    final textStyle = TextStyle(
      color: const Color(0xFF667085),
      fontSize: 13,
      fontWeight: FontWeight.w700,
      decoration: TextDecoration.underline,
      decorationColor: dividerColor,
    );

    Widget link(
      String label,
      Uri uri,
      Key key,
      ParentalGateDestination destination,
    ) {
      return InkWell(
        key: key,
        onTap: () async {
          if (await showParentalGate(context, destination: destination)) {
            await _launchUri(uri, windowName: '_blank');
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
          child: Text(label, style: textStyle),
        ),
      );
    }

    return Center(
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          link(
            'Privacy Policy',
            GlobalSettingsScreen.privacyPolicyUri,
            const Key('home-privacy-policy-link'),
            ParentalGateDestination.privacy,
          ),
          const Text('|', style: TextStyle(color: dividerColor)),
          link(
            'Terms of Service',
            GlobalSettingsScreen.termsOfServiceUri,
            const Key('home-terms-of-service-link'),
            ParentalGateDestination.terms,
          ),
        ],
      ),
    );
  }
}
