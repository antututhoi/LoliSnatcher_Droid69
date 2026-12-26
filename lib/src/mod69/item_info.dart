import 'dart:async';

import 'package:html/parser.dart' show parse;

import 'package:lolisnatcher/src/boorus/booru_type.dart';
import 'package:lolisnatcher/src/boorus/gelbooru_alikes_handler.dart';
import 'package:lolisnatcher/src/boorus/idol_sankaku_handler.dart';
import 'package:lolisnatcher/src/boorus/sankaku_handler.dart';
import 'package:lolisnatcher/src/data/booru.dart';
import 'package:lolisnatcher/src/data/booru_item.dart';
import 'package:lolisnatcher/src/data/tag.dart';
import 'package:lolisnatcher/src/data/tag_type.dart';
import 'package:lolisnatcher/src/handlers/booru_handler.dart';
import 'package:lolisnatcher/src/handlers/booru_handler_factory.dart';
import 'package:lolisnatcher/src/handlers/settings_handler.dart';
import 'package:lolisnatcher/src/handlers/tag_handler.dart';
import 'package:lolisnatcher/src/utils/dio_network.dart';
import 'package:lolisnatcher/src/utils/logger.dart';

/// 69 mod: favourites and the downloaded list only store links and tag names.
/// The file name needs more (md5, post date, which tag is the artist / parody / character),
/// so this finds the site an item came from and asks it again before the download.
class Mod69ItemInfo {
  Mod69ItemInfo._();

  static final RegExp _md5 = RegExp(r'(?<![0-9a-fA-F])[0-9a-fA-F]{32}(?![0-9a-fA-F])');

  /// md5 of the item, or the one written in its file link (null = unknown)
  static String? md5Of(BooruItem item) {
    final own = item.md5String ?? '';
    if (own.length == 32) return own;
    // merged tabs keep a different kind of hash in md5String, so the link goes first there
    final path = Uri.tryParse(item.fileURL)?.path ?? item.fileURL;
    return _md5.allMatches(path).lastOrNull?.group(0)?.toLowerCase() ?? (own.isEmpty ? null : own);
  }

  static String? idOf(BooruItem item) {
    final own = item.serverId ?? '';
    if (own.isNotEmpty) return own;
    final uri = Uri.tryParse(item.postURL);
    if (uri == null) return null;
    final q = uri.queryParameters['id'] ?? '';
    if (q.isNotEmpty) return q;
    return uri.pathSegments.where((s) => RegExp(r'^\d+$').hasMatch(s)).lastOrNull;
  }

  /// The saved site this item belongs to. Only looks when [booru] is the favourites / downloaded list.
  static Booru sourceOf(BooruItem item, Booru booru) {
    if (booru.type?.isFavouritesOrDownloads != true) return booru;
    final fileHost = Uri.tryParse(item.fileURL)?.host ?? '';
    final postHost = Uri.tryParse(item.postURL)?.host ?? '';
    for (final b in SettingsHandler.instance.booruList) {
      if (b.type?.isFavouritesOrDownloads == true) continue;
      final host = Uri.tryParse(b.baseURL ?? '')?.host ?? '';
      if (host.isEmpty) continue;
      final samePost =
          postHost.isNotEmpty &&
          (postHost == host ||
              switch (b.type) {
                BooruType.IdolSankaku => IdolSankakuHandler.knownUrls.contains(postHost),
                BooruType.Sankaku => SankakuHandler.knownPostUrls.contains(postHost),
                _ => false,
              });
      if (samePost || fileHost == host) return b;
    }
    return booru;
  }

  /// true when the app does not know yet what kind of tag this is (artist, parody, normal …)
  static bool _unknown(Tag t) =>
      t.tagType == TagType.none &&
      TagHandler.instance.getTag(t.fullString).tagType == TagType.none &&
      !TagHandler.instance.hasTagAndNotStale(t.fullString);

  /// Sites hand their tag types over in the background; give that a moment.
  static Future<void> _settle(bool Function() needsTypes) async {
    for (int i = 0; i < 15 && needsTypes(); i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
  }

  static bool _asks(String template, List<String> names) =>
      names.any((n) => template.contains('%$n%') || template.contains('{$n}'));

  /// Fills in what the name [template] needs and the item does not have yet. Never throws.
  static Future<void> complete(BooruItem item, Booru source, String template) async {
    final bool onlyLinks = (item.md5String ?? '').isEmpty && (item.postDate ?? '').isEmpty;
    item.md5String ??= md5Of(item);
    item.serverId ??= idOf(item);
    if (source.type?.isFavouritesOrDownloads == true) return;

    // these two sites have neither tag types nor an md5 to give, asking again would be for nothing
    final bool plain = source.type?.isPhilomena == true || source.type?.isBooruOnRails == true;
    bool needsTypes() =>
        !plain && _asks(template, ['artist', 'copyright', 'character']) && item.tagsList.any(_unknown);
    bool needsPost() =>
        (_asks(template, ['date']) && (item.postDate ?? '').isEmpty) ||
        (!plain && _asks(template, ['md5']) && (item.md5String ?? '').isEmpty) ||
        (_asks(template, ['rating']) && (item.rating ?? '').isEmpty);
    if (!needsTypes() && !needsPost()) return;

    try {
      await _ask(item, source, needsTypes, onlyLinks || needsPost()).timeout(const Duration(seconds: 25));
    } catch (e, s) {
      Logger.Inst().log(e.toString(), 'Mod69ItemInfo', 'complete', LogTypes.exception, s: s);
    }
  }

  static Future<void> _ask(
    BooruItem item,
    Booru source,
    bool Function() needsTypes,
    bool searchPost,
  ) async {
    final id = item.serverId ?? '';

    // 1. the same post from the site's search
    if (searchPost && id.isNotEmpty) {
      final made = BooruHandlerFactory().getBooruHandler([source], 5);
      final handler = made.booruHandler;
      await handler.search('id:$id', made.startingPage + 1, withCaptchaCheck: false);
      BooruItem? post;
      for (final e in handler.fetched) {
        final same =
            e.postURL == item.postURL ||
            e.serverId == id ||
            ((e.md5String ?? '').isNotEmpty && e.md5String == item.md5String);
        if (same) {
          post = e;
          break;
        }
      }
      if (post != null) {
        if ((item.md5String ?? '').isEmpty) item.md5String = post.md5String;
        item.postDate ??= post.postDate;
        item.postDateFormat ??= post.postDateFormat;
        item.rating ??= post.rating;
        item.score ??= post.score;
        item.fileWidth ??= post.fileWidth;
        item.fileHeight ??= post.fileHeight;
        if (post.tagsList.isNotEmpty) item.tagsList = post.tagsList;
        await _settle(needsTypes);
      }
    }

    final handler = BooruHandlerFactory().getBooruHandler([source], null).booruHandler;

    // 2. tag types from the site's tag list
    if (needsTypes() && handler.shouldPopulateTags) {
      final unknown = item.tagsList
          .where(_unknown)
          .map((t) => t.fullString)
          .toList();
      for (int i = 0; i < unknown.length && i < 300; i += 100) {
        final List<Tag> typed = await handler.genTagObjects(unknown.skip(i).take(100).toList());
        for (final t in typed) {
          await TagHandler.instance.putTag(
            t,
            dbEnabled: SettingsHandler.instance.dbEnabled,
            preferTypeIfNone: true,
          );
        }
      }
    }

    // sites the app itself never asks for tag types
    if (needsTypes() && source.type?.isMoebooru == true && id.isNotEmpty) {
      await _moebooruTypes(id, source, handler);
    } else if (needsTypes() && handler is GelbooruAlikesHandler && !handler.hasLoadItemSupport) {
      await _pageTypes(item, handler);
    }

    // 3. the post's own page (fills the tag types; works on a copy, so the item's links stay as they are)
    if (needsTypes() && handler.hasLoadItemSupport) {
      await handler.loadItem(
        item: BooruItem(
          fileURL: item.fileURL,
          sampleURL: item.sampleURL,
          thumbnailURL: item.thumbnailURL,
          tagsList: item.tagsList,
          postURL: item.postURL,
          serverId: item.serverId,
        ),
      );
      await _settle(needsTypes);
    }
  }

  static const Map<String, TagType> _typeNames = {
    'artist': TagType.artist,
    'copyright': TagType.copyright,
    'character': TagType.character,
    'general': TagType.none,
    'meta': TagType.meta,
    'metadata': TagType.meta,
  };

  /// yande.re, Konachan …: the post together with the type of each of its tags
  static Future<void> _moebooruTypes(String id, Booru source, BooruHandler handler) async {
    final response = await DioNetwork.get(
      '${source.baseURL}/post.json?api_version=2&include_tags=1&limit=1&tags=id:$id',
      headers: handler.getHeaders(),
    );
    final data = response.data;
    final tags = data is Map ? data['tags'] : null;
    if (tags is! Map) return;
    for (final e in tags.entries) {
      await TagHandler.instance.addTagsWithType(
        [e.key.toString()],
        _typeNames[e.value.toString()] ?? TagType.none,
      );
    }
  }

  /// Safebooru, tbib …: the list of tags beside the picture on the post's page
  static Future<void> _pageTypes(BooruItem item, BooruHandler handler) async {
    if (item.postURL.isEmpty) return;
    final response = await DioNetwork.get(item.postURL, headers: handler.getHeaders());
    final page = parse(response.data.toString());
    for (final li in page.querySelectorAll('li[class*="tag-type-"]')) {
      final kind = RegExp(r'tag-type-(\w+)').firstMatch(li.className)?.group(1);
      final name = li
          .querySelectorAll('a')
          .map((a) => a.text.trim())
          .where((x) => x.isNotEmpty && !const ['?', '+', '-', '–'].contains(x))
          .lastOrNull;
      if (name == null) continue;
      await TagHandler.instance.addTagsWithType(
        [name.replaceAll(' ', '_')],
        _typeNames[kind] ?? TagType.none,
      );
    }
  }
}
