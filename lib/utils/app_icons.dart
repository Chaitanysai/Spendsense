/// Registry for the bundled SVG icon family (UI-001 pilot).
///
/// One family, one place: every custom glyph the pilot paints is a solid
/// 20x20 SVG from freesvgicons.org Collection #470 (Steve Schoger, MIT),
/// bundled under `assets/icons/svg/` — provenance, per-icon IDs and hashes
/// live in `assets/icons/svg/CREDITS.md`. Call sites name the role here
/// instead of repeating path strings, and [all] lets tests verify that
/// every registered file is actually bundled.
///
/// Material [IconData] remains the fallback everywhere registration is
/// optional (see `NavItem.svgAsset` and `QuickAction.svgAsset`), so widgets
/// that have not migrated keep rendering exactly as before.
class AppIcons {
  AppIcons._();

  static const String _dir = 'assets/icons/svg';

  // Floating navigation.
  static const String home = '$_dir/home.svg';
  static const String calendar = '$_dir/calendar.svg';
  static const String chartBar = '$_dir/chart-bar.svg';
  static const String creditCard = '$_dir/credit-card.svg';
  static const String cog = '$_dir/cog.svg';

  // Home quick actions and hero chrome.
  static const String arrowThickDown = '$_dir/arrow-thick-down.svg';
  static const String arrowThickUp = '$_dir/arrow-thick-up.svg';
  static const String refresh = '$_dir/refresh.svg';
  static const String viewList = '$_dir/view-list.svg';
  static const String addSolid = '$_dir/add-solid.svg';
  static const String shield = '$_dir/shield.svg';
  static const String exclamationSolid = '$_dir/exclamation-solid.svg';
  static const String tuning = '$_dir/tuning.svg';

  // Transaction categories (see `CategoryStyle.svgFor`).
  static const String coffee = '$_dir/coffee.svg';
  static const String shoppingCart = '$_dir/shopping-cart.svg';
  static const String locationGasStation = '$_dir/location-gas-station.svg';
  static const String travelCar = '$_dir/travel-car.svg';
  static const String document = '$_dir/document.svg';
  static const String film = '$_dir/film.svg';
  static const String heart = '$_dir/heart.svg';
  static const String chartPie = '$_dir/chart-pie.svg';
  static const String mobileDevices = '$_dir/mobile-devices.svg';
  static const String swap = '$_dir/swap.svg';
  static const String currencyDollar = '$_dir/currency-dollar.svg';
  static const String wallet = '$_dir/wallet.svg';
  static const String tag = '$_dir/tag.svg';

  // UI-002 expansion, registered for rollout specimens. Screens migrate to
  // these only after the physical-device performance gate and owner visual
  // approval (see SPENDSENSE_UI_002 report); bundling them now changes no
  // production screen. Same collection/license/provenance as above.
  // Note: upstream spells chevrons `cheveron-*`.
  static const String cheveronRight = '$_dir/cheveron-right.svg';
  static const String viewShow = '$_dir/view-show.svg';
  static const String viewHide = '$_dir/view-hide.svg';
  static const String search = '$_dir/search.svg';
  static const String trash = '$_dir/trash.svg';
  static const String clipboard = '$_dir/clipboard.svg';
  static const String compose = '$_dir/compose.svg';
  static const String notification = '$_dir/notification.svg';
  static const String chatBubbleDots = '$_dir/chat-bubble-dots.svg';
  static const String envelope = '$_dir/envelope.svg';
  static const String editPencil = '$_dir/edit-pencil.svg';
  static const String close = '$_dir/close.svg';
  static const String checkmark = '$_dir/checkmark.svg';
  static const String informationOutline = '$_dir/information-outline.svg';
  static const String lockClosed = '$_dir/lock-closed.svg';
  static const String user = '$_dir/user.svg';
  static const String download = '$_dir/download.svg';
  static const String starFull = '$_dir/star-full.svg';

  // UI-003 app-wide expansion (same collection/license/provenance).
  static const String brightnessUp = '$_dir/brightness-up.svg';
  static const String brightnessDown = '$_dir/brightness-down.svg';
  static const String minusSolid = '$_dir/minus-solid.svg';
  static const String upload = '$_dir/upload.svg';
  static const String cheveronDown = '$_dir/cheveron-down.svg';
  static const String cheveronLeft = '$_dir/cheveron-left.svg';
  static const String cheveronUp = '$_dir/cheveron-up.svg';
  static const String checkmarkOutline = '$_dir/checkmark-outline.svg';
  static const String time = '$_dir/time.svg';
  static const String cloud = '$_dir/cloud.svg';
  static const String printer = '$_dir/printer.svg';
  static const String attachment = '$_dir/attachment.svg';
  static const String musicNotes = '$_dir/music-notes.svg';
  static const String volumeUp = '$_dir/volume-up.svg';
  static const String volumeDown = '$_dir/volume-down.svg';
  static const String link = '$_dir/link.svg';
  static const String map = '$_dir/map.svg';
  static const String globe = '$_dir/globe.svg';
  static const String key = '$_dir/key.svg';
  static const String folder = '$_dir/folder.svg';
  static const String menu = '$_dir/menu.svg';
  static const String filter = '$_dir/filter.svg';
  static const String library = '$_dir/library.svg';
  static const String bolt = '$_dir/bolt.svg';
  static const String lightBulb = '$_dir/light-bulb.svg';
  static const String mic = '$_dir/mic.svg';
  static const String photo = '$_dir/photo.svg';
  static const String question = '$_dir/question.svg';
  static const String arrowRight = '$_dir/arrow-right.svg';
  static const String arrowLeft = '$_dir/arrow-left.svg';
  static const String colorPalette = '$_dir/color-palette.svg';
  static const String education = '$_dir/education.svg';
  static const String portfolio = '$_dir/portfolio.svg';

  /// Every bundled glyph, for asset-bundle tests. Keep in sync with the
  /// constants above — `ui001_pilot_test` asserts each file exists.
  static const List<String> all = [
    home,
    calendar,
    chartBar,
    creditCard,
    cog,
    arrowThickDown,
    arrowThickUp,
    refresh,
    viewList,
    addSolid,
    shield,
    exclamationSolid,
    tuning,
    coffee,
    shoppingCart,
    locationGasStation,
    travelCar,
    document,
    film,
    heart,
    chartPie,
    mobileDevices,
    swap,
    currencyDollar,
    wallet,
    tag,
    cheveronRight,
    viewShow,
    viewHide,
    search,
    trash,
    clipboard,
    compose,
    notification,
    chatBubbleDots,
    envelope,
    editPencil,
    close,
    checkmark,
    informationOutline,
    lockClosed,
    user,
    download,
    starFull,
    brightnessUp,
    brightnessDown,
    minusSolid,
    upload,
    cheveronDown,
    cheveronLeft,
    cheveronUp,
    checkmarkOutline,
    time,
    cloud,
    printer,
    attachment,
    musicNotes,
    volumeUp,
    volumeDown,
    link,
    map,
    globe,
    key,
    folder,
    menu,
    filter,
    library,
    bolt,
    lightBulb,
    mic,
    photo,
    question,
    arrowRight,
    arrowLeft,
    colorPalette,
    education,
    portfolio,
  ];
}
