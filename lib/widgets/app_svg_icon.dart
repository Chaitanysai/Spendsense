import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../utils/app_icons.dart';

/// Bundled-SVG equivalent for a Material [IconData], or null to keep the
/// Material glyph (UI-003 app-wide modernization). This is the single
/// migration table shared widgets consult (starting with `IconWell`):
/// call sites keep passing `IconData`, wells paint the SVG family where an
/// honest equivalent exists, and everything else — including glyphs tests
/// address by icon (hero eye, transaction source marks, nav fallbacks in
/// tests) — renders exactly as before. Rotation covers the thick-arrow
/// pair reused for directional meanings (45° = NE/SW, −45° = SE).
({String asset, double rotationDegrees})? svgForMaterialIcon(IconData icon) {
  return switch (icon) {
    Icons.home_rounded => (asset: AppIcons.home, rotationDegrees: 0.0),
    Icons.calendar_today_rounded ||
    Icons.date_range_rounded ||
    Icons.calendar_month_rounded ||
    Icons.today_rounded ||
    Icons.event_note_rounded ||
    Icons.event_available_rounded ||
    Icons.event_repeat_outlined ||
    Icons.edit_calendar_rounded ||
    Icons.event_rounded =>
      (asset: AppIcons.calendar, rotationDegrees: 0.0),
    Icons.insights_rounded ||
    Icons.bar_chart_rounded ||
    Icons.show_chart_rounded ||
    Icons.auto_graph_rounded =>
      (asset: AppIcons.chartBar, rotationDegrees: 0.0),
    Icons.pie_chart_rounded ||
    Icons.pie_chart_outline_rounded ||
    Icons.donut_small_outlined =>
      (asset: AppIcons.chartPie, rotationDegrees: 0.0),
    Icons.credit_card_rounded || Icons.payments_rounded || Icons.payments_outlined =>
      (asset: AppIcons.creditCard, rotationDegrees: 0.0),
    Icons.settings_rounded => (asset: AppIcons.cog, rotationDegrees: 0.0),
    Icons.tune_rounded => (asset: AppIcons.tuning, rotationDegrees: 0.0),
    Icons.search_rounded ||
    Icons.search_off_rounded ||
    Icons.manage_search_rounded ||
    Icons.person_search_rounded =>
      (asset: AppIcons.search, rotationDegrees: 0.0),
    Icons.person_rounded ||
    Icons.person_outline_rounded ||
    Icons.person_outlined ||
    Icons.person_off_outlined ||
    Icons.contacts_outlined ||
    Icons.contact_page_outlined =>
      (asset: AppIcons.user, rotationDegrees: 0.0),
    Icons.lock_rounded ||
    Icons.lock_outline_rounded ||
    Icons.lock_outlined =>
      (asset: AppIcons.lockClosed, rotationDegrees: 0.0),
    Icons.mail_rounded ||
    Icons.mail_outline_rounded ||
    Icons.mail_outlined ||
    Icons.mark_email_read_rounded =>
      (asset: AppIcons.envelope, rotationDegrees: 0.0),
    Icons.sms_rounded || Icons.sms_outlined || Icons.forum_rounded || Icons.chat_rounded =>
      (asset: AppIcons.chatBubbleDots, rotationDegrees: 0.0),
    Icons.smart_toy_rounded || Icons.support_agent_outlined =>
      (asset: AppIcons.chatBubbleDots, rotationDegrees: 0.0),
    Icons.edit_rounded ||
    Icons.edit_outlined ||
    Icons.edit_note_rounded =>
      (asset: AppIcons.editPencil, rotationDegrees: 0.0),
    Icons.fact_check_outlined || Icons.select_all_rounded =>
      (asset: AppIcons.clipboard, rotationDegrees: 0.0),
    Icons.summarize_rounded ||
    Icons.summarize_outlined ||
    Icons.description_rounded ||
    Icons.receipt_long_rounded ||
    Icons.notes_rounded =>
      (asset: AppIcons.document, rotationDegrees: 0.0),
    Icons.shopping_bag_rounded ||
    Icons.shopping_bag_outlined ||
    Icons.shopping_cart_rounded ||
    Icons.storefront_outlined ||
    Icons.storefront_rounded =>
      (asset: AppIcons.shoppingCart, rotationDegrees: 0.0),
    Icons.visibility_outlined ||
    Icons.visibility_rounded ||
    Icons.visibility =>
      (asset: AppIcons.viewShow, rotationDegrees: 0.0),
    Icons.visibility_off_outlined ||
    Icons.visibility_off_rounded ||
    Icons.visibility_off =>
      (asset: AppIcons.viewHide, rotationDegrees: 0.0),
    Icons.history_rounded ||
    Icons.history_outlined ||
    Icons.schedule_rounded ||
    Icons.access_time_rounded ||
    Icons.timer_outlined ||
    Icons.timer_rounded =>
      (asset: AppIcons.time, rotationDegrees: 0.0),
    Icons.cloud_rounded ||
    Icons.cloud_outlined ||
    Icons.cloud_done_rounded ||
    Icons.cloud_off_rounded ||
    Icons.cloud_off_outlined =>
      (asset: AppIcons.cloud, rotationDegrees: 0.0),
    Icons.download_rounded ||
    Icons.download_outlined ||
    Icons.install_mobile_rounded ||
    Icons.system_update_rounded ||
    Icons.system_update_alt_rounded ||
    Icons.system_update_alt_outlined =>
      (asset: AppIcons.download, rotationDegrees: 0.0),
    Icons.upload_rounded ||
    Icons.upload_outlined ||
    Icons.upload_file_outlined ||
    Icons.save_alt_rounded ||
    Icons.save_alt_outlined =>
      (asset: AppIcons.upload, rotationDegrees: 0.0),
    Icons.mic_rounded ||
    Icons.mic_none_rounded ||
    Icons.mic_outlined ||
    Icons.record_voice_over_outlined =>
      (asset: AppIcons.mic, rotationDegrees: 0.0),
    Icons.photo_rounded ||
    Icons.photo_outlined ||
    Icons.image_rounded ||
    Icons.image_outlined ||
    Icons.photo_camera_back_outlined =>
      (asset: AppIcons.photo, rotationDegrees: 0.0),
    Icons.notifications_rounded ||
    Icons.notifications_outlined ||
    Icons.notifications_active_outlined =>
      (asset: AppIcons.notification, rotationDegrees: 0.0),
    Icons.shield_outlined ||
    Icons.shield_rounded ||
    Icons.verified_user_outlined ||
    Icons.verified_user_rounded =>
      (asset: AppIcons.shield, rotationDegrees: 0.0),
    Icons.check_rounded || Icons.check =>
      (asset: AppIcons.checkmark, rotationDegrees: 0.0),
    Icons.check_circle_rounded ||
    Icons.check_circle_outline_rounded ||
    Icons.verified_rounded =>
      (asset: AppIcons.checkmarkOutline, rotationDegrees: 0.0),
    Icons.close_rounded || Icons.close || Icons.clear_rounded || Icons.cancel_outlined =>
      (asset: AppIcons.close, rotationDegrees: 0.0),
    Icons.delete_rounded ||
    Icons.delete_outlined ||
    Icons.delete_outline_rounded =>
      (asset: AppIcons.trash, rotationDegrees: 0.0),
    Icons.info_rounded ||
    Icons.info_outline_rounded ||
    Icons.info_outlined =>
      (asset: AppIcons.informationOutline, rotationDegrees: 0.0),
    Icons.error_rounded ||
    Icons.error_outline_rounded ||
    Icons.warning_rounded ||
    Icons.warning_amber_rounded =>
      (asset: AppIcons.exclamationSolid, rotationDegrees: 0.0),
    Icons.help_rounded ||
    Icons.help_outline_rounded ||
    Icons.help_outlined ||
    Icons.question_mark_rounded =>
      (asset: AppIcons.question, rotationDegrees: 0.0),
    Icons.folder_rounded ||
    Icons.folder_outlined ||
    Icons.folder_open_rounded =>
      (asset: AppIcons.folder, rotationDegrees: 0.0),
    Icons.menu_rounded || Icons.menu =>
      (asset: AppIcons.menu, rotationDegrees: 0.0),
    Icons.filter_alt_rounded ||
    Icons.filter_list_rounded ||
    Icons.filter_list_outlined =>
      (asset: AppIcons.filter, rotationDegrees: 0.0),
    Icons.account_balance_rounded ||
    Icons.account_balance_outlined ||
    Icons.library_books_rounded ||
    Icons.business_rounded =>
      (asset: AppIcons.library, rotationDegrees: 0.0),
    Icons.bolt_rounded || Icons.flash_on_rounded || Icons.offline_bolt_rounded =>
      (asset: AppIcons.bolt, rotationDegrees: 0.0),
    Icons.lightbulb_rounded || Icons.lightbulb_outlined =>
      (asset: AppIcons.lightBulb, rotationDegrees: 0.0),
    Icons.qr_code_rounded ||
    Icons.qr_code_scanner_rounded ||
    Icons.mobile_friendly_rounded ||
    Icons.devices_rounded =>
      (asset: AppIcons.mobileDevices, rotationDegrees: 0.0),
    Icons.savings_rounded ||
    Icons.savings_outlined ||
    Icons.account_balance_wallet_rounded ||
    Icons.account_balance_wallet_outlined =>
      (asset: AppIcons.wallet, rotationDegrees: 0.0),
    Icons.attach_money_rounded || Icons.currency_rupee_rounded =>
      (asset: AppIcons.currencyDollar, rotationDegrees: 0.0),
    Icons.swap_horiz_rounded || Icons.swap_vert_rounded || Icons.repeat_rounded || Icons.repeat_outlined =>
      (asset: AppIcons.swap, rotationDegrees: 0.0),
    Icons.trending_up_rounded || Icons.north_east_rounded =>
      (asset: AppIcons.arrowThickUp, rotationDegrees: 45.0),
    Icons.south_west_rounded =>
      (asset: AppIcons.arrowThickDown, rotationDegrees: 45.0),
    Icons.trending_down_rounded || Icons.south_east_rounded =>
      (asset: AppIcons.arrowThickDown, rotationDegrees: -45.0),
    Icons.north_west_rounded =>
      (asset: AppIcons.arrowThickUp, rotationDegrees: -45.0),
    // arrow_upward/downward deliberately unmapped: sort indicators that
    // tests address by icon stay Material (UI-003).
    Icons.arrow_forward_rounded || Icons.arrow_forward =>
      (asset: AppIcons.arrowRight, rotationDegrees: 0.0),
    Icons.arrow_back_rounded || Icons.arrow_back =>
      (asset: AppIcons.arrowLeft, rotationDegrees: 0.0),
    Icons.local_gas_station_rounded || Icons.local_gas_station_outlined =>
      (asset: AppIcons.locationGasStation, rotationDegrees: 0.0),
    Icons.directions_car_rounded || Icons.directions_car_outlined =>
      (asset: AppIcons.travelCar, rotationDegrees: 0.0),
    Icons.restaurant_rounded || Icons.restaurant_outlined =>
      (asset: AppIcons.coffee, rotationDegrees: 0.0),
    Icons.movie_rounded || Icons.movie_outlined || Icons.subscriptions_rounded =>
      (asset: AppIcons.film, rotationDegrees: 0.0),
    Icons.favorite_rounded || Icons.favorite_outline_rounded || Icons.favorite_border =>
      (asset: AppIcons.heart, rotationDegrees: 0.0),
    Icons.category_rounded ||
    Icons.category_outlined ||
    Icons.label_rounded ||
    Icons.label_outlined ||
    Icons.sell_outlined =>
      (asset: AppIcons.tag, rotationDegrees: 0.0),
    Icons.music_note_rounded || Icons.graphic_eq_rounded || Icons.graphic_eq_outlined =>
      (asset: AppIcons.musicNotes, rotationDegrees: 0.0),
    Icons.attach_file_rounded || Icons.attach_file_outlined =>
      (asset: AppIcons.attachment, rotationDegrees: 0.0),
    Icons.link_rounded || Icons.link_outlined =>
      (asset: AppIcons.link, rotationDegrees: 0.0),
    Icons.location_on_rounded ||
    Icons.location_on_outlined ||
    Icons.place_rounded ||
    Icons.map_rounded ||
    Icons.map_outlined =>
      (asset: AppIcons.map, rotationDegrees: 0.0),
    Icons.language_rounded || Icons.public_rounded || Icons.public_outlined =>
      (asset: AppIcons.globe, rotationDegrees: 0.0),
    Icons.key_rounded || Icons.key_outlined || Icons.vpn_key_rounded || Icons.vpn_key_outlined =>
      (asset: AppIcons.key, rotationDegrees: 0.0),
    Icons.volume_up_rounded || Icons.volume_up_outlined =>
      (asset: AppIcons.volumeUp, rotationDegrees: 0.0),
    Icons.volume_down_rounded ||
    Icons.volume_down_outlined ||
    Icons.volume_off_rounded ||
    Icons.volume_off_outlined ||
    Icons.volume_mute_rounded =>
      (asset: AppIcons.volumeDown, rotationDegrees: 0.0),
    Icons.chevron_right_rounded || Icons.keyboard_arrow_right_rounded =>
      (asset: AppIcons.cheveronRight, rotationDegrees: 0.0),
    Icons.chevron_left_rounded || Icons.keyboard_arrow_left_rounded =>
      (asset: AppIcons.cheveronLeft, rotationDegrees: 0.0),
    Icons.keyboard_arrow_up_rounded || Icons.expand_less_rounded =>
      (asset: AppIcons.cheveronUp, rotationDegrees: 0.0),
    Icons.keyboard_arrow_down_rounded ||
    Icons.expand_more_rounded ||
    Icons.arrow_drop_down_rounded ||
    Icons.arrow_drop_down =>
      (asset: AppIcons.cheveronDown, rotationDegrees: 0.0),
    Icons.light_mode_rounded || Icons.light_mode_outlined || Icons.wb_sunny_rounded =>
      (asset: AppIcons.brightnessUp, rotationDegrees: 0.0),
    Icons.dark_mode_rounded || Icons.dark_mode_outlined || Icons.nightlight_round =>
      (asset: AppIcons.brightnessDown, rotationDegrees: 0.0),
    Icons.emoji_events_rounded || Icons.star_rounded || Icons.star_border =>
      (asset: AppIcons.starFull, rotationDegrees: 0.0),
    Icons.school_rounded || Icons.school_outlined =>
      (asset: AppIcons.education, rotationDegrees: 0.0),
    Icons.work_rounded || Icons.work_outlined || Icons.work_history_outlined =>
      (asset: AppIcons.portfolio, rotationDegrees: 0.0),
    Icons.palette_rounded || Icons.palette_outlined =>
      (asset: AppIcons.colorPalette, rotationDegrees: 0.0),
    Icons.print_rounded || Icons.print_outlined =>
      (asset: AppIcons.printer, rotationDegrees: 0.0),
    _ => null,
  };
}

/// Drop-in glyph: paints the bundled SVG equivalent of [icon] where one
/// exists (see [svgForMaterialIcon]), otherwise the Material [Icon]
/// unchanged — same size/colour contract, so shared renderers can swap
/// `Icon(...)` for this one-for-one during the app-wide migration.
class AppGlyphIcon extends StatelessWidget {
  final IconData icon;
  final double? size;
  final Color? color;

  const AppGlyphIcon(this.icon, {super.key, this.size, this.color});

  @override
  Widget build(BuildContext context) {
    final mapped = svgForMaterialIcon(icon);
    if (mapped != null) {
      return AppSvgIcon(
        mapped.asset,
        size: size,
        color: color,
        rotationDegrees: mapped.rotationDegrees,
      );
    }
    return Icon(icon, size: size, color: color);
  }
}

/// One bundled SVG glyph from the [AppIcons] family, tinted to [color].
///
/// Flutter has no built-in SVG renderer, and writing a path parser for six
/// path commands would duplicate `flutter_svg` (MIT, pure Dart — no native
/// code, no Android/Gradle changes, no `minSdk` impact). The bundled files
/// keep `fill="currentColor"`; the [ColorFilter] below repaints them in the
/// caller's resolved ink, so contrast math stays in `AppColors` exactly as
/// it does for Material glyphs.
///
/// Semantics are always excluded: every call site already carries its label
/// (nav slot, dock slot, tile, hero toggle), and a decorative glyph must
/// never become a second TalkBack stop.
class AppSvgIcon extends StatelessWidget {
  final String asset;
  final double? size;
  final Color? color;

  /// Clockwise rotation in degrees. The dock reuses the thick up/down pair
  /// turned 45 degrees (north-east income, south-west expense) instead of
  /// bundling four near-duplicate diagonal glyphs. Layout size is unchanged;
  /// the parent wells do not clip.
  final double rotationDegrees;

  const AppSvgIcon(
    this.asset, {
    super.key,
    this.size,
    this.color,
    this.rotationDegrees = 0,
  });

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final resolvedSize = size ?? iconTheme.size;
    final resolvedColor = color ?? iconTheme.color;
    Widget child = ExcludeSemantics(
      child: SvgPicture.asset(
        asset,
        width: resolvedSize,
        height: resolvedSize,
        colorFilter: resolvedColor == null
            ? null
            : ColorFilter.mode(resolvedColor, BlendMode.srcIn),
      ),
    );
    if (resolvedSize != null) {
      // A tight parent (a fixed 40dp well or InputDecoration.prefixIcon's 48dp
      // minimum) otherwise wins over the SVG's requested size and the glyph
      // blows up. Unconstrain the exact-size box so [resolvedSize] is honoured
      // everywhere; the parent's own alignment/centering then positions it,
      // exactly like a Material Icon.
      child = UnconstrainedBox(
        child: SizedBox(
          width: resolvedSize,
          height: resolvedSize,
          child: child,
        ),
      );
    }
    if (rotationDegrees != 0) {
      child = Transform.rotate(
        angle: rotationDegrees * math.pi / 180,
        child: child,
      );
    }
    return child;
  }
}
