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
  ];
}
