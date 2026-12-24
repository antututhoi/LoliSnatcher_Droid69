import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:dio/dio.dart';

import 'package:lolisnatcher/src/data/booru.dart';
import 'package:lolisnatcher/src/data/booru_item.dart';
import 'package:lolisnatcher/src/handlers/database_handler.dart';
import 'package:lolisnatcher/src/handlers/service_handler.dart';
import 'package:lolisnatcher/src/handlers/settings_handler.dart';
import 'package:lolisnatcher/src/mod69/downloaded_log.dart';
import 'package:lolisnatcher/src/mod69/item_info.dart';
import 'package:lolisnatcher/src/mod69/naming.dart';
import 'package:lolisnatcher/src/mod69/saved_folders.dart';
import 'package:lolisnatcher/src/services/saf_file_cache.dart';
import 'package:lolisnatcher/src/utils/dio_network.dart';
import 'package:lolisnatcher/src/utils/logger.dart';
import 'package:lolisnatcher/src/utils/tools.dart';

class ImageWriter {
  ImageWriter() {
    setPaths();
  }
  final SettingsHandler settingsHandler = SettingsHandler.instance;
  String path = '', cacheRootPath = '';

  /// return null - file already exists
  /// return String - file saved
  /// return Error - something went wrong
  Future write(
    BooruItem item,
    Booru booru,
    void Function(int, int)? onProgress,
    bool ignoreExists,
    void Function(CancelToken)? onCancelTokenCreate, {
    String folder = '',
    bool unfavourite = false,
    bool original = false,
  }) async {
    // 69 mod: [original] = the full file exactly as the site has it (hold download, or HD on a marked item)
    // 69 mod: favourites / downloaded list -> the site the item really came from (name, headers)
    booru = Mod69ItemInfo.sourceOf(item, booru);
    await setPaths();
    final bool useSaf = Platform.isAndroid && settingsHandler.extPathOverride.isNotEmpty;

    // 69 mod: look for this file where it was saved before, and in the folder it would go to now.
    // Also when the "downloaded" mark was cleared, so it is never saved a second time.
    final before = await Mod69SavedFolders.get(item);
    final String? md5 = Mod69ItemInfo.md5Of(item);
    if (!ignoreExists && before != null) {
      if (await _mod69Find(useSaf, before.path, before.folder, [before.name], md5)) {
        return _mod69AlreadyThere(item, unfavourite);
      }
    }
    // no tab folder (e.g. from the downloaded list) -> the folder this file went into before
    String basePath = this.path;
    if (folder.isEmpty && before != null && before.path.startsWith('content://') == useSaf) {
      basePath = before.path;
      folder = before.folder;
    }
    if (!ignoreExists && await _mod69Find(useSaf, basePath, folder, const [], md5)) {
      return _mod69AlreadyThere(item, unfavourite);
    }

    // 69 mod: favourites only know the links; ask the site for what the name template needs
    await Mod69ItemInfo.complete(item, booru, settingsHandler.mod69NameTemplate);
    final String fileName = getFilename(item, booru);
    final bool uniqueName = _mod69UniqueName(fileName, item);

    final String safBase = basePath;
    // 69 mod: sub folder (tab name). For normal folders it becomes part of the path.
    final String path = useSaf ? safBase : (folder.isNotEmpty ? '$basePath$folder/' : basePath);
    if (!useSaf && folder.isNotEmpty) {
      try {
        await Directory(path).create(recursive: true);
      } catch (_) {}
    }

    // Don't do anything if file already exists
    final File image = File(path + fileName);
    bool fileExists = await image.exists();
    if (!fileExists && !ignoreExists && uniqueName) {
      final String base = fileName.contains('.') ? fileName.substring(0, fileName.lastIndexOf('.')) : fileName;
      fileExists = await _mod69Find(useSaf, basePath, folder, [
        fileName,
        for (final e in ['webp', 'mp4', 'webm', 'jpg', 'png', 'gif']) '$base.$e',
      ], Mod69ItemInfo.md5Of(item));
    }
    if (!ignoreExists && !fileExists && item.isSnatched.value == true) {
      // 69 mod: "downloaded before" only counts if the file is really there (missing files download again).
      // With a name that can't be recognised, trust the mark.
      if (!uniqueName && (before?.name ?? '').isEmpty) return _mod69AlreadyThere(item, unfavourite);
      item.isSnatched.value = false;
    }
    if (!ignoreExists && fileExists) return _mod69AlreadyThere(item, unfavourite);
    try {
      final fileNameSplit = fileName.split('.');
      final fileNameWoutExt = fileNameSplit.sublist(0, fileNameSplit.length - 1).join('.');

      final headers = {
        'Accept': '*/*',
        'Content-Type': '*/*',
        ...await Tools.getFileCustomHeaders(booru, item: item, checkForReferer: true),
      };

      final String url = ((!original && settingsHandler.snatchMode.isSample && item.sampleURL.isNotEmpty)
          ? item.sampleURL
          : item.fileURL);
      final bool mod69Convert = Platform.isAndroid && settingsHandler.mod69UseHelper && !original;

      final cancelToken = CancelToken();
      if (onCancelTokenCreate != null) {
        onCancelTokenCreate(cancelToken);
      }

      // 69 mod: storage folder: always through the app's cache, then one finished write
      // (no long-open files: rclone / RSAF only uploads closed files)
      if (useSaf) {
        // 69 mod: download into the app's cache, convert there, then write only the finished file
        // to the storage folder (rclone: one upload, not two)
        final String tmpDir = '${await ServiceHandler.getCacheDir()}mod69_dl/';
        await Directory(tmpDir).create(recursive: true);
        final String tmpPath = '$tmpDir${DateTime.now().microsecondsSinceEpoch}.${item.fileExt}';
        try {
          await DioNetwork.download(
            url,
            tmpPath,
            options: Options(
              responseType: ResponseType.bytes,
              contentType: '*/*',
            ),
            headers: headers,
            onReceiveProgress: onProgress,
            cancelToken: cancelToken,
          );
          final saved = await ServiceHandler.mod69SaveProcessed(
            tmpPath: tmpPath,
            fileName: fileNameWoutExt,
            fileExt: item.fileExt!,
            mediaType: item.mediaType.toJson(),
            savePath: '$path/',
            subDir: folder.isEmpty ? null : folder,
            options: settingsHandler.mod69HelperOptions,
            original: !mod69Convert,
            waitUpload: settingsHandler.mod69WaitUpload,
            // 69 mod: "download again" replaces the old copy instead of adding "(1)"
            replace: uniqueName,
          );
          if (saved == null) throw Exception('Could not save the file to the storage folder');
          await Mod69SavedFolders.remember(
            item,
            safBase,
            folder,
            Mod69DownloadedLog.lastProcessed?.name ?? fileName,
          );
        } finally {
          try {
            final f = File(tmpPath);
            if (await f.exists()) await f.delete();
          } catch (_) {}
        }
      } else if (Platform.isAndroid && settingsHandler.extPathOverride.isNotEmpty) {
        await DioNetwork.downloadCustom(
          url,
          '$path/',
          fileNameWoutExt,
          item.fileExt!,
          item.mediaType.toJson(),
          options: Options(
            responseType: ResponseType.bytes,
            contentType: '*/*',
          ),
          headers: headers,
          onReceiveProgress: onProgress,
          cancelToken: cancelToken,
          subDir: folder.isEmpty ? null : folder,
          mod69Process: mod69Convert,
        );
      } else {
        await DioNetwork.download(
          url,
          '$path/$fileName',
          options: Options(
            responseType: ResponseType.bytes,
            contentType: '*/*',
          ),
          headers: headers,
          onReceiveProgress: onProgress,
          cancelToken: cancelToken,
        );
        // 69 mod: convert with 69-Media Helper (normal folders)
        if (mod69Convert) {
          await ServiceHandler.mod69Process('$path$fileName', options: settingsHandler.mod69HelperOptions);
        }
        final String savedName = Mod69DownloadedLog.lastProcessed?.name ?? fileName;
        _mod69Listings[path]?.names.add(savedName);
        await Mod69SavedFolders.remember(item, basePath, folder, savedName);
      }

      try {
        // 69 mod: only when "write JSON" is really on and shown as on (it is only allowed with a custom folder)
        if (settingsHandler.jsonWrite && (!Platform.isAndroid || settingsHandler.extPathOverride.isNotEmpty)) {
          if (Platform.isAndroid &&
              settingsHandler.extPathOverride.isNotEmpty &&
              await ServiceHandler.getAndroidSDKVersion() >= 31) {
            final String? safPath = await ServiceHandler.createFileStreamFromSAFDirectory(
              fileNameWoutExt,
              'application/json',
              'json',
              '$path/',
            );
            if (safPath != null) {
              await ServiceHandler.writeStreamToFileFromSAFDirectory(
                safPath,
                Uint8List.fromList(jsonEncode(item.toJson()).codeUnits),
              );
              await ServiceHandler.closeStreamToFileFromSAFDirectory(safPath);
            }
          } else if (Platform.isAndroid && await ServiceHandler.getAndroidSDKVersion() < 31) {
            final File jsonFile = File('$path$fileNameWoutExt.json');
            await jsonFile.writeAsString(
              jsonEncode(item.toJson()),
              mode: FileMode.write,
              flush: true,
            );
          }
        }
      } catch (e, s) {
        Logger.Inst().log(
          e.toString(),
          'ImageWriter',
          'write',
          LogTypes.exception,
          s: s,
        );
      }

      print('Image written: $path$fileName');
      // 69 mod: show it in the downloads panel
      Mod69DownloadedLog.add(item, booru, fileName);
      SAFFileCache.instance.onFileCreated(fileName);
      item.isSnatched.value = true;
      if (settingsHandler.dbEnabled) {
        await settingsHandler.dbHandler.updateBooruItem(item, BooruUpdateMode.local);
      }

      try {
        if (Platform.isAndroid) {
          if (settingsHandler.extPathOverride.isNotEmpty && await ServiceHandler.getAndroidSDKVersion() >= 31) {
            // TODO disabled for now, because it causes huge delays if user has a lot of saved files
            // final bool result = await ServiceHandler.existsFileFromSAFDirectory(path, fileName);
            // if (!result) {
            //   throw Exception('SAF file not found');
            // }
          } else {
            await ServiceHandler.callMediaScanner(image.path);
          }
        }
      } catch (e, s) {
        Logger.Inst().log(
          e.toString(),
          'ImageWriter',
          'write',
          LogTypes.exception,
          s: s,
        );
        return e;
      }
    } catch (e, s) {
      // 69 mod: next download press tests the folder again
      if (e is! DioException || !CancelToken.isCancel(e)) ServiceHandler.mod69TestedFolder = '';
      Logger.Inst().log(
        e.toString(),
        'ImageWriter',
        'write',
        LogTypes.exception,
        s: s,
      );
      return e;
    }
    return fileName;
  }

  /// 69 mod: does the name belong to this one post only (it has the md5, the id or the site's file name)?
  /// If not, two different posts can share a name, so a file with that name proves nothing.
  bool _mod69UniqueName(String fileName, BooruItem item) {
    if (settingsHandler.mod69NameTemplate.trim().isEmpty) return true;
    final String md5 = Mod69ItemInfo.md5Of(item) ?? '';
    final String id = item.serverId ?? '';
    final String t = settingsHandler.mod69NameTemplate;
    bool asks(String n) => t.contains('%$n%') || t.contains('{$n}');
    return (md5.isNotEmpty && fileName.contains(md5)) ||
        (id.isNotEmpty && asks('id') && fileName.contains(id)) ||
        asks('name');
  }

  /// 69 mod: file names per normal folder, kept a short while
  static final Map<String, ({DateTime at, Set<String> names})> _mod69Listings = {};

  /// 69 mod: is one of [names], or any file with [md5] in its name, in this folder?
  Future<bool> _mod69Find(bool saf, String base, String folder, List<String> names, String? md5) async {
    final wanted = names.where((n) => n.isNotEmpty).toList();
    if (wanted.isEmpty && (md5 ?? '').isEmpty) return false;
    if (base.startsWith('content://')) {
      if (!Platform.isAndroid) return false;
      return ServiceHandler.mod69ExistsInFolder('$base/', folder.isEmpty ? null : folder, wanted, md5: md5);
    }
    if (saf) return false;
    final String dir = folder.isEmpty ? base : '$base$folder/';
    for (final n in wanted) {
      if (await File('$dir$n').exists()) return true;
    }
    if ((md5 ?? '').isEmpty) return false;
    var list = _mod69Listings[dir];
    if (list == null || DateTime.now().difference(list.at).inMinutes >= 2) {
      final found = <String>{};
      try {
        final d = Directory(dir);
        if (await d.exists()) {
          await for (final e in d.list(followLinks: false)) {
            if (e is File) found.add(e.path.substring(e.path.lastIndexOf('/') + 1));
          }
        }
      } catch (_) {}
      list = (at: DateTime.now(), names: found);
      _mod69Listings[dir] = list;
    }
    return list.names.any((n) => n.contains(md5!));
  }

  /// 69 mod: the file is in the folder already: mark it as downloaded, nothing to do
  Future<Null> _mod69AlreadyThere(BooruItem item, bool unfavourite) async {
    item.isSnatched.value = true;
    // "download favourites, then remove them"
    if (unfavourite && item.isFavourite.value == true) {
      item.isFavourite.value = false;
    }
    if (settingsHandler.dbEnabled) {
      await settingsHandler.dbHandler.updateBooruItem(item, BooruUpdateMode.local);
    }
    return null;
  }

  String getFilename(
    BooruItem item,
    Booru booru,
  ) {
    final int queryLastIndex = item.fileURL.lastIndexOf('?');
    final int lastIndex = queryLastIndex != -1 ? queryLastIndex : item.fileURL.length;
    String fileName = '';
    if (booru.type?.isBooruOnRails == true || booru.type?.isPhilomena == true) {
      fileName = '${item.fileNameExtras}.${item.fileExt!}';
    } else if (booru.type?.isHydrus == true) {
      fileName = '${item.fileNameExtras}_${item.md5String}.${item.fileExt}';
    } else if (booru.baseURL!.contains('yande.re') || booru.baseURL!.contains('paheal.net')) {
      fileName = '${booru.name}_${item.md5String}.${item.fileExt}';
    } else {
      fileName = '${booru.name!}_${item.fileURL.substring(item.fileURL.lastIndexOf("/") + 1, lastIndex)}';
    }
    // 69 mod: optional name template
    final custom = Mod69Naming.build(settingsHandler.mod69NameTemplate, item, booru, fileName);
    if (custom != null) fileName = custom;
    print('filename is $fileName');
    return fileName;
  }

  Future<String> getFilePath(
    BooruItem item,
    Booru booru,
  ) async {
    await setPaths();
    final String fileName = getFilename(item, booru);
    return path + fileName;
  }

  Stream<Map<String, dynamic>> writeMultiple(
    List<BooruItem> snatched,
    Booru booru,
    int cooldown,
    void Function(int, int)? onProgress,
    bool ignoreExists,
    void Function(CancelToken)? onCancelTokenCreate,
    bool Function()? onRetryCurrent, {
    bool Function()? mod69Stopped,
    String folder = '',
    bool unfavourite = false,
    bool original = false,
  }) async* {
    int snatchedCounter = 1;
    final List<BooruItem> existsList = [], failedList = [], cancelledList = [];
    bool skipColldown = false;
    for (int i = 0; i < snatched.length; i++) {
      // 69 mod: "Stop" in the notification: the rest can be started again from the downloads panel
      if (mod69Stopped?.call() ?? false) {
        cancelledList.addAll(snatched.skip(i));
        break;
      }
      bool retryCurrent = false;

      if (skipColldown) {
        skipColldown = false;
      } else {
        await Future.delayed(Duration(milliseconds: cooldown));
      }

      final snatchResult = await write(
        snatched.elementAt(i),
        booru,
        onProgress,
        ignoreExists,
        onCancelTokenCreate,
        folder: folder,
        unfavourite: unfavourite,
        original: original,
      );
      if (snatchResult == null) {
        existsList.add(snatched[i]);
        skipColldown = true;
        // 69 mod: already downloaded – still remove it from favourites
        if (unfavourite && snatched[i].isFavourite.value == true) {
          snatched[i].isFavourite.value = false;
          if (settingsHandler.dbEnabled) {
            await settingsHandler.dbHandler.updateBooruItem(snatched[i], BooruUpdateMode.local);
          }
        }
      } else if (snatchResult is! String) {
        if (snatchResult is DioException && CancelToken.isCancel(snatchResult)) {
          retryCurrent = onRetryCurrent?.call() ?? false;
          if (!retryCurrent) {
            cancelledList.add(snatched[i]);
          }
        } else {
          failedList.add(snatched[i]);
        }
      }

      if (retryCurrent) {
        i--;
        continue;
      }
      snatchedCounter++;
      yield {
        'snatched': snatchedCounter,
      };
    }

    yield {
      'snatched': snatchedCounter,
      'exists': existsList,
      'failed': failedList,
      'cancelled': cancelledList,
    };
  }

  Future<File?> writeCacheFromBytes(
    String fileURL,
    List<int> bytes,
    String typeFolder, {
    required String fileNameExtras,
    bool clearName = true,
  }) async {
    File? image;
    try {
      await setPaths();
      final String cachePath = '$cacheRootPath$typeFolder/';
      // print("write cahce from bytes:: cache path is $cachePath");
      await Directory(cachePath).create(recursive: true);

      final String fileName = sanitizeName(
        clearName ? parseThumbUrlToName(fileURL) : fileURL,
        fileNameExtras: fileNameExtras,
      );
      image = File(cachePath + fileName);
      await image.writeAsBytes(bytes, flush: true);
    } catch (e) {
      print('Image Writer Exception :: cache write bytes :: $e');
      return null;
    }
    return image;
  }

  // Deletes file from given cache folder
  // returns true if successful, false if there was an exception and null if file didn't exist
  Future deleteFileFromCache(
    String fileURL,
    String typeFolder, {
    required String fileNameExtras,
  }) async {
    try {
      await setPaths();
      final String cachePath = '$cacheRootPath$typeFolder/';
      final String fileName = sanitizeName(parseThumbUrlToName(fileURL), fileNameExtras: fileNameExtras);
      final File file = File(cachePath + fileName);
      if (await file.exists()) {
        await file.delete();
        return true;
      } else {
        return null;
      }
    } catch (e) {
      print('Image Writer Exception :: delete from cache :: $e');
      return false;
    }
  }

  Future deleteCacheFolder(String typeFolder) async {
    try {
      await setPaths();
      final String cachePath = '$cacheRootPath$typeFolder/';
      final Directory folder = Directory(cachePath);
      if (await folder.exists()) {
        await folder.delete(recursive: true);
        return true;
      } else {
        return null;
      }
    } catch (e) {
      print('Image Writer Exception :: delete cache folder :: $e');
      return false;
    }
  }

  Future<String?> getCachePath(
    String fileURL,
    String typeFolder, {
    required String fileNameExtras,
    bool clearName = true,
  }) async {
    String cachePath;
    try {
      await setPaths();
      cachePath = '$cacheRootPath$typeFolder/';

      final String fileName = sanitizeName(
        clearName ? parseThumbUrlToName(fileURL) : fileURL,
        fileNameExtras: fileNameExtras,
      );
      final File cacheFile = File(cachePath + fileName);
      if (await cacheFile.exists()) {
        if (await cacheFile.length() > 0) {
          return cachePath + fileName;
        } else {
          // somehow some files can save with zero bytes - we remove them
          await cacheFile.delete();
          return null;
        }
      } else {
        return null;
      }
    } catch (e) {
      print('Image Writer Exception :: get cache path :: $e');
      return null;
    }
  }

  Future<String> getCachePathString(
    String fileURL,
    String typeFolder, {
    required String fileNameExtras,
    bool clearName = true,
  }) async {
    await setPaths();
    String cachePath;
    cachePath = '$cacheRootPath$typeFolder/';

    final String fileName = sanitizeName(
      clearName ? parseThumbUrlToName(fileURL) : fileURL,
      fileNameExtras: fileNameExtras,
    );
    return cachePath + fileName;
  }

  // calculates cache (total or by type) size and file count
  Future<Map<String, int>> getCacheStat(String? typeFolder) async {
    String cacheDirPath;
    int fileNum = 0;
    int totalSize = 0;
    try {
      await setPaths();
      cacheDirPath = "$cacheRootPath${typeFolder ?? ''}/";

      final Directory cacheDir = Directory(cacheDirPath);
      if (await cacheDir.exists()) {
        final List<FileSystemEntity> files = await cacheDir.list(recursive: true, followLinks: false).toList();
        for (final FileSystemEntity file in files) {
          if (file is File) {
            fileNum++;
            totalSize += await file.length();
          }
        }
      }
    } catch (e) {
      print('Image Writer Exception :: get cache stat :: $e');
    }

    return {'fileNum': fileNum, 'totalSize': totalSize};
  }

  static const List<String> cleanableFolders = ['thumbnails', 'samples', 'media', 'WebView'];

  /// 1. Temp file cleanup (always): removes .temp_* and 0-byte files from ALL folders
  /// 2. Stale cleanup (if cacheDuration > 0): removes old files from cleanable folders
  /// 3. Size overflow cleanup (if cacheSize > 0): removes oldest files until under limit
  Future<void> cleanupCache() async {
    try {
      await setPaths();
      await compute(
        _cleanupCacheIsolate,
        _CacheCleanupConfig(
          cacheRootPath: cacheRootPath,
          cacheDurationMs: settingsHandler.cacheDuration.inMilliseconds,
          cacheSizeLimitBytes: (settingsHandler.cacheSize * pow(1024, 3)).toInt(),
          cleanableFolders: cleanableFolders,
        ),
      );
    } catch (e) {
      print('Image Writer Exception :: cleanupCache :: $e');
    }
  }

  static Future<void> _cleanupCacheIsolate(_CacheCleanupConfig config) async {
    final String rootPath = config.cacheRootPath;

    final allFolderPaths = <String>[];
    try {
      final rootDir = Directory('$rootPath/');
      if (await rootDir.exists()) {
        await for (final entity in rootDir.list(followLinks: false)) {
          if (entity is Directory) {
            allFolderPaths.add(entity.path);
          }
        }
      }
    } catch (_) {}

    for (final folderPath in allFolderPaths) {
      try {
        final dir = Directory(folderPath);
        if (!await dir.exists()) continue;

        await for (final entity in dir.list(recursive: true, followLinks: false)) {
          if (entity is! File) continue;
          try {
            final name = entity.path.split(Platform.pathSeparator).last;
            final bool isTemp = name.contains('.temp_');
            final bool isZeroBytes = isTemp ? false : (await entity.length()) == 0;
            if (isTemp || isZeroBytes) {
              await entity.delete();
            }
          } catch (_) {}
        }
      } catch (_) {}
    }

    final cleanablePaths = <String>[];
    for (final folder in config.cleanableFolders) {
      cleanablePaths.add('$rootPath$folder');
    }

    if (config.cacheDurationMs > 0) {
      final timeNow = DateTime.now().millisecondsSinceEpoch;

      for (final folderPath in cleanablePaths) {
        try {
          final dir = Directory(folderPath);
          if (!await dir.exists()) continue;

          await for (final entity in dir.list(recursive: true, followLinks: false)) {
            if (entity is! File) continue;
            try {
              final lastModified = await entity.lastModified();
              final age = timeNow - lastModified.millisecondsSinceEpoch;
              if (age > config.cacheDurationMs) {
                await entity.delete();
              }
            } catch (_) {}
          }
        } catch (_) {}
      }
    }

    if (config.cacheSizeLimitBytes > 0) {
      final List<_CacheFileEntry> allFiles = [];
      int totalSize = 0;

      for (final folderPath in cleanablePaths) {
        try {
          final dir = Directory(folderPath);
          if (!await dir.exists()) continue;

          await for (final entity in dir.list(recursive: true, followLinks: false)) {
            if (entity is! File) continue;
            try {
              final stat = await entity.stat();
              totalSize += stat.size;
              allFiles.add(
                _CacheFileEntry(
                  path: entity.path,
                  size: stat.size,
                  modified: stat.modified,
                ),
              );
            } catch (_) {}
          }
        } catch (_) {}
      }

      if (totalSize > config.cacheSizeLimitBytes) {
        allFiles.sort((a, b) => a.modified.compareTo(b.modified));

        int deletedSize = 0;
        final int overflowSize = totalSize - config.cacheSizeLimitBytes;

        for (final entry in allFiles) {
          if (deletedSize >= overflowSize) break;
          try {
            await File(entry.path).delete();
            deletedSize += entry.size;
          } catch (_) {}
        }
      }
    }
  }

  String parseThumbUrlToName(String thumbURL) {
    String result = '';
    if (thumbURL.contains('Hydrus-Client')) {
      result = "hydrusThumb_${thumbURL.split("&")[0].split("=")[1]}";
    } else {
      final int queryLastIndex = thumbURL.lastIndexOf('?'); // Sankaku fix
      final int lastIndex = queryLastIndex != -1 ? queryLastIndex : thumbURL.length;
      result = thumbURL.substring(thumbURL.lastIndexOf('/') + 1, lastIndex);
      if (result.startsWith('thumb.')) {
        //Paheal/shimmie(?) fix
        final String unthumbedURL = thumbURL.replaceAll('/thumb', '');
        result = unthumbedURL.substring(unthumbedURL.lastIndexOf('/') + 1);
      }
    }

    return result;
  }

  String sanitizeName(String fileName, {required String fileNameExtras}) {
    return '${Tools.sanitize(fileNameExtras)}${Tools.sanitize(fileName)}';
  }

  Future<String> writeMascotImage(String contentUri) async {
    await setPaths();
    if (contentUri.isNotEmpty) {
      final Uint8List? fileBytes = await ServiceHandler.getSAFFile(contentUri);
      final String fileExt = await ServiceHandler.getSAFFileExtension(contentUri);
      if (fileBytes != null && fileExt.isNotEmpty) {
        final String path = await ServiceHandler.getConfigDir();
        await File('${path}mascot.$fileExt').writeAsBytes(fileBytes);
        return '${path}mascot.$fileExt';
      }
    }
    return '';
  }

  Future<bool> setPaths() async {
    if (path.isEmpty) {
      if (settingsHandler.extPathOverride.isEmpty) {
        path = await ServiceHandler.getPicturesDir();
      } else {
        path = settingsHandler.extPathOverride;
      }
    }

    if (cacheRootPath.isEmpty) {
      cacheRootPath = await ServiceHandler.getCacheDir();
    }

    // print('path: $path');
    // print('cache path: $cacheRootPath');
    return true;
  }
}

class _CacheCleanupConfig {
  const _CacheCleanupConfig({
    required this.cacheRootPath,
    required this.cacheDurationMs,
    required this.cacheSizeLimitBytes,
    required this.cleanableFolders,
  });

  final String cacheRootPath;
  final int cacheDurationMs;
  final int cacheSizeLimitBytes;
  final List<String> cleanableFolders;
}

class _CacheFileEntry {
  const _CacheFileEntry({
    required this.path,
    required this.size,
    required this.modified,
  });

  final String path;
  final int size;
  final DateTime modified;
}
