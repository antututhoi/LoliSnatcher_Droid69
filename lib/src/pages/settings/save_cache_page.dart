import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:lolisnatcher/src/mod69/folder_tools.dart';
import 'package:lolisnatcher/src/data/settings/image_quality.dart';
import 'package:lolisnatcher/src/data/settings/video_cache_mode.dart';
import 'package:lolisnatcher/src/handlers/service_handler.dart';
import 'package:lolisnatcher/src/mod69/naming.dart';
import 'package:lolisnatcher/src/handlers/settings_handler.dart';
import 'package:lolisnatcher/src/services/image_writer.dart';
import 'package:lolisnatcher/src/services/image_writer_isolate.dart';
import 'package:lolisnatcher/src/utils/extensions.dart';
import 'package:lolisnatcher/src/utils/tools.dart';
import 'package:lolisnatcher/src/widgets/common/flash_elements.dart';
import 'package:lolisnatcher/src/widgets/common/settings_widgets.dart';

class SaveCachePage extends StatefulWidget {
  const SaveCachePage({super.key});

  @override
  State<SaveCachePage> createState() => _SaveCachePageState();
}

class _SaveCachePageState extends State<SaveCachePage> {
  final SettingsHandler settingsHandler = SettingsHandler.instance;
  final ImageWriter imageWriter = ImageWriter();

  final TextEditingController snatchCooldownController = TextEditingController();
  final TextEditingController cacheSizeController = TextEditingController();
  final TextEditingController mod69NameController = TextEditingController();
  final TextEditingController mod69MaxBoxController = TextEditingController();
  bool mod69ToWebp = true, mod69GifToVideo = true, mod69VideoAv1 = true;
  int mod69VideoHeight = 480;
  int mod69WebpQuality = 85, mod69SpeedLimit = 0;
  bool mod69WaitUpload = false;
  String mod69Picker = 'materialfiles';

  late VideoCacheMode videoCacheMode;
  late String extPathOverride;
  late ImageQuality snatchMode;
  bool jsonWrite = false,
      mod69TabFolders = true,
      mod69UseHelper = true,
      thumbnailCache = true,
      mediaCache = false,
      downloadNotifications = true,
      snatchOnFavourite = false,
      favouriteOnSnatch = false;

  static const List<_CacheType> cacheTypes = [
    _CacheType(_CacheTypeEnum.total, null),
    // TODO ask before deleting favicons, since they cause unneeded network requests on each render if not cached
    _CacheType(_CacheTypeEnum.favicons, 'favicons'),
    _CacheType(_CacheTypeEnum.thumbnails, 'thumbnails'),
    _CacheType(_CacheTypeEnum.samples, 'samples'),
    _CacheType(_CacheTypeEnum.media, 'media'),
    _CacheType(_CacheTypeEnum.webView, 'WebView'),
  ]; // {displayed name, cache folder}
  List<Map<String, dynamic>> cacheStats = [];
  Duration cacheDuration = Duration.zero;
  Isolate? isolate;

  @override
  void initState() {
    super.initState();

    snatchCooldownController.text = settingsHandler.snatchCooldown.toString();
    thumbnailCache = settingsHandler.thumbnailCache;
    mediaCache = settingsHandler.mediaCache;
    videoCacheMode = settingsHandler.videoCacheMode;
    extPathOverride = settingsHandler.extPathOverride;
    snatchMode = settingsHandler.snatchMode;
    jsonWrite = settingsHandler.jsonWrite;
    mod69TabFolders = settingsHandler.mod69TabFolders;
    mod69UseHelper = settingsHandler.mod69UseHelper;
    mod69NameController.text = settingsHandler.mod69NameTemplate;
    mod69MaxBoxController.text = settingsHandler.mod69MaxBox.toString();
    mod69ToWebp = settingsHandler.mod69ToWebp;
    mod69GifToVideo = settingsHandler.mod69GifToVideo;
    mod69VideoAv1 = settingsHandler.mod69VideoAv1;
    mod69VideoHeight = settingsHandler.mod69VideoHeight;
    mod69WebpQuality = settingsHandler.mod69WebpQuality;
    mod69SpeedLimit = settingsHandler.mod69SpeedLimit;
    mod69WaitUpload = settingsHandler.mod69WaitUpload;
    if (Platform.isAndroid) {
      ServiceHandler.mod69PickerGet().then((v) {
        if (mounted && v != null) setState(() => mod69Picker = v);
      });
    }
    cacheDuration = settingsHandler.cacheDuration;
    cacheSizeController.text = settingsHandler.cacheSize.toString();
    downloadNotifications = settingsHandler.downloadNotifications;
    snatchOnFavourite = settingsHandler.snatchOnFavourite;
    favouriteOnSnatch = settingsHandler.favouriteOnSnatch;

    getCacheStats(null);
  }

  @override
  void dispose() {
    snatchCooldownController.dispose();
    mod69MaxBoxController.dispose();
    cacheSizeController.dispose();
    isolate?.kill(priority: Isolate.immediate);
    isolate = null;
    super.dispose();
  }

  Future<void> getCacheStats(String? folder) async {
    if (folder != null) {
      // delete selected folder stats + global
      cacheStats.removeWhere((e) => e['type'] == folder || e['type'] == '' || e['type'] == null);
    } else {
      cacheStats = [];
    }

    final cacheTypesToGet = folder == null
        ? cacheTypes
        : cacheTypes.where((e) => e.folder == folder || e.folder == null).toList();

    for (final _CacheType type in cacheTypesToGet) {
      final ReceivePort receivePort = ReceivePort();
      isolate = await Isolate.spawn(_isolateEntry, receivePort.sendPort);

      receivePort.listen((dynamic data) async {
        if (mounted) {
          if (data is SendPort) {
            data.send({
              'path': await ServiceHandler.getCacheDir(),
              'type': type.folder,
            });
          } else {
            cacheStats.add(data);
            setState(() {});
          }
        }
      });
    }
    return;
  }

  static Future<void> _isolateEntry(dynamic d) async {
    final ReceivePort receivePort = ReceivePort();
    d.send(receivePort.sendPort);

    final config = await receivePort.first;
    d.send(await ImageWriterIsolate(config['path']).getCacheStat(config['type']));
  }

  Future<void> _onPopInvoked(_, _) async {
    settingsHandler.snatchCooldown = int.parse(snatchCooldownController.text);
    settingsHandler.jsonWrite = jsonWrite;
    settingsHandler.mod69TabFolders = mod69TabFolders;
    settingsHandler.mod69UseHelper = mod69UseHelper;
    settingsHandler.mod69NameTemplate = mod69NameController.text.trim();
    settingsHandler.mod69MaxBox = int.tryParse(mod69MaxBoxController.text.trim()) ?? 1280;
    settingsHandler.mod69ToWebp = mod69ToWebp;
    settingsHandler.mod69GifToVideo = mod69GifToVideo;
    settingsHandler.mod69VideoAv1 = mod69VideoAv1;
    settingsHandler.mod69VideoHeight = mod69VideoHeight;
    settingsHandler.mod69WebpQuality = mod69WebpQuality;
    settingsHandler.mod69SpeedLimit = mod69SpeedLimit;
    settingsHandler.mod69WaitUpload = mod69WaitUpload;
    settingsHandler.mediaCache = mediaCache;
    settingsHandler.thumbnailCache = thumbnailCache;
    settingsHandler.videoCacheMode = videoCacheMode;
    settingsHandler.cacheDuration = cacheDuration;
    settingsHandler.cacheSize = int.parse(cacheSizeController.text);
    settingsHandler.extPathOverride = extPathOverride;
    settingsHandler.snatchMode = snatchMode;
    settingsHandler.downloadNotifications = downloadNotifications;
    settingsHandler.snatchOnFavourite = snatchOnFavourite;
    settingsHandler.favouriteOnSnatch = favouriteOnSnatch;
    await settingsHandler.saveSettings(restate: false);
  }

  void setPath(String path) {
    if (path.isNotEmpty) {
      settingsHandler.extPathOverride = path;
    }
  }

  Widget buildCacheButton(_CacheType type) {
    final Map<String, dynamic> stat = cacheStats.firstWhere(
      (stat) => stat['type'] == type.folder,
      orElse: () => {
        'type': 'loading',
        'totalSize': -1,
        'fileNum': -1,
      },
    );
    final String? folder = type.folder;
    final String label = type.type.locName;
    final String size = Tools.formatBytes(stat['totalSize']!, 2);
    final int fileCount = stat['fileNum'] ?? 0;
    final bool isEmpty = stat['fileNum'] == 0 || stat['totalSize'] == 0;
    final bool isLoading = stat['type'] == 'loading';
    final String text = isLoading
        ? context.loc.settings.cache.loading
        : (isEmpty
              ? context.loc.settings.cache.empty
              : (fileCount == 1
                    ? context.loc.settings.cache.inFileSingular(size: size)
                    : context.loc.settings.cache.inFilesPlural(size: size, count: fileCount)));

    final bool allowedToClear = folder != null && folder != 'favicons' && !isEmpty;

    return SettingsButton(
      name: '$label: $text',
      icon: isLoading ? const CircularProgressIndicator() : Icon(allowedToClear ? Icons.delete_forever : null),
      action: () async {
        if (allowedToClear) {
          FlashElements.showSnackbar(
            context: context,
            position: FlashPosition.top,
            duration: const Duration(seconds: 2),
            title: Text(
              context.loc.settings.cache.cacheCleared,
              style: const TextStyle(fontSize: 20),
            ),
            content: Text(
              context.loc.settings.cache.clearedCacheType(type: label),
              style: const TextStyle(fontSize: 16),
            ),
            leadingIcon: Icons.delete_forever,
            leadingIconColor: Colors.red,
            leadingIconSize: 40,
            sideColor: Colors.yellow,
          );
          await imageWriter.deleteCacheFolder(folder);
          await getCacheStats(folder);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: _onPopInvoked,
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: SettingsAppBar(
          title: context.loc.settings.cache.title,
        ),
        body: Center(
          child: ListView(
            children: [
              SettingsOptionsList<ImageQuality>(
                value: snatchMode,
                items: ImageQuality.values,
                onChanged: (ImageQuality? newValue) {
                  setState(() {
                    snatchMode = newValue ?? ImageQuality.defaultValue;
                  });
                },
                title: context.loc.settings.cache.snatchQuality,
                itemTitleBuilder: (e) => e?.locName ?? '',
              ),
              SettingsTextInput(
                controller: snatchCooldownController,
                title: context.loc.settings.cache.snatchCooldown,
                inputType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                resetText: () => settingsHandler.map['snatchCooldown']!['default']!.toString(),
                numberButtons: true,
                numberStep: 50,
                numberMin: 0,
                numberMax: double.infinity,
                validator: (String? value) {
                  final int? parse = int.tryParse(value ?? '');
                  if (value == null || value.isEmpty) {
                    return context.loc.validationErrors.required;
                  } else if (parse == null) {
                    return context.loc.settings.cache.pleaseEnterAValidTimeout;
                  } else if (parse < 10) {
                    return context.loc.settings.cache.biggerThan10;
                  } else {
                    return null;
                  }
                },
              ),
              SettingsToggle(
                value: downloadNotifications,
                onChanged: (newValue) {
                  setState(() {
                    downloadNotifications = newValue;
                  });
                },
                title: context.loc.settings.cache.showDownloadNotifications,
              ),
              SettingsToggle(
                value: snatchOnFavourite,
                onChanged: (newValue) {
                  setState(() {
                    snatchOnFavourite = newValue;
                  });
                },
                trailingIcon: const Row(
                  children: [
                    Icon(Icons.favorite, color: Colors.red),
                    Icon(Icons.arrow_right_alt_rounded),
                    Icon(Icons.save),
                  ],
                ),
                title: context.loc.settings.cache.snatchItemsOnFavouriting,
              ),
              SettingsToggle(
                value: favouriteOnSnatch,
                onChanged: (newValue) {
                  setState(() {
                    favouriteOnSnatch = newValue;
                  });
                },
                trailingIcon: const Row(
                  children: [
                    Icon(Icons.save),
                    Icon(Icons.arrow_right_alt_rounded),
                    Icon(Icons.favorite, color: Colors.red),
                  ],
                ),
                title: context.loc.settings.cache.favouriteItemsOnSnatching,
              ),
              SettingsTextInput(
                controller: mod69NameController,
                title: '69- File name (empty = normal names)',
                hintText: '%date% - %artist% - %copyright% - %md5%.%ext%',
                titleAsLabel: true,
                floatingLabelBehavior: FloatingLabelBehavior.always,
                clearable: true,
                autocorrect: false,
                enableSuggestions: false,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'Use: ${Mod69Naming.placeholders}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              SettingsToggle(
                value: mod69UseHelper,
                onChanged: (newValue) {
                  setState(() {
                    mod69UseHelper = newValue;
                  });
                },
                title: '69- Convert downloads with 69-Media Helper',
                subtitle: const Text('Uses the settings below (only for this app). Hold download for the original file.'),
              ),
              if (mod69UseHelper) ...[
                SettingsTextInput(
                  controller: mod69MaxBoxController,
                  title: '69- Max picture size (box, 0 = full size)',
                  inputType: TextInputType.number,
                  inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                  resetText: () => '1280',
                  numberButtons: true,
                  numberStep: 160,
                  numberMin: 0,
                  numberMax: 20000,
                  subtitle: const Text('Pictures and GIFs fit inside this many pixels wide and high, keeping their shape. Only made smaller.'),
                ),
                SettingsToggle(
                  value: mod69ToWebp,
                  onChanged: (v) => setState(() => mod69ToWebp = v),
                  title: '69- Pictures to WebP',
                  subtitle: const Text('Kept only when the WebP is smaller'),
                ),
                if (mod69ToWebp)
                  SettingsDropdown<int>(
                    value: const [50, 60, 70, 75, 80, 85, 90, 95, 100].contains(mod69WebpQuality) ? mod69WebpQuality : 85,
                    items: const [50, 60, 70, 75, 80, 85, 90, 95, 100],
                    onChanged: (int? v) {
                      if (v == null) return;
                      setState(() => mod69WebpQuality = v);
                    },
                    title: '69- WebP quality',
                    subtitle: const Text('Higher = better picture, bigger file'),
                    itemTitleBuilder: (int? v) => v == 85 ? '85 (default)' : '$v',
                  ),
                SettingsToggle(
                  value: mod69GifToVideo,
                  onChanged: (v) => setState(() => mod69GifToVideo = v),
                  title: '69- GIF to AV1 MP4',
                  subtitle: const Text('With a cover picture inside. The GIF is kept when the MP4 is bigger'),
                ),
                SettingsToggle(
                  value: mod69VideoAv1,
                  onChanged: (v) => setState(() => mod69VideoAv1 = v),
                  title: '69- Videos to AV1 MP4',
                  subtitle: const Text('With a cover picture inside. Kept as downloaded when AV1 is not smaller. Slow on phones without an AV1 chip'),
                ),
                if (mod69VideoAv1)
                  SettingsDropdown<int>(
                    value: const [360, 480, 540, 720, 1080].contains(mod69VideoHeight) ? mod69VideoHeight : 480,
                    items: const [360, 480, 540, 720, 1080],
                    onChanged: (int? v) {
                      if (v == null) return;
                      setState(() => mod69VideoHeight = v);
                    },
                    title: '69- Video size (only made smaller)',
                    itemTitleBuilder: (int? v) => '${v}p',
                  ),
              ],
              if (Platform.isAndroid)
                SettingsToggle(
                  value: mod69WaitUpload,
                  onChanged: (bool v) => setState(() => mod69WaitUpload = v),
                  title: '69- Wait for rclone upload',
                  subtitle: const Text('Each file is marked done only after RSAF finished uploading it (slower, but sure)'),
                ),
              SettingsDropdown<int>(
                value: const [0, 256, 512, 1024, 2048, 5120].contains(mod69SpeedLimit) ? mod69SpeedLimit : 0,
                items: const [0, 256, 512, 1024, 2048, 5120],
                onChanged: (int? v) {
                  if (v == null) return;
                  setState(() => mod69SpeedLimit = v);
                },
                title: '69- Download speed limit',
                subtitle: const Text('Per file being downloaded'),
                itemTitleBuilder: (int? v) => switch (v) {
                  0 => 'No limit',
                  256 => '256 KB/s',
                  512 => '512 KB/s',
                  1024 => '1 MB/s',
                  2048 => '2 MB/s',
                  _ => '5 MB/s',
                },
              ),
              if (Platform.isAndroid)
                SettingsDropdown<String>(
                  value: mod69Picker,
                  items: const ['materialfiles', 'mixplorer', 'system'],
                  onChanged: (String? newValue) {
                    if (newValue == null) return;
                    setState(() {
                      mod69Picker = newValue;
                    });
                    ServiceHandler.mod69PickerSet(newValue);
                  },
                  title: '69- Folder / file picker',
                  trailingIcon: const Icon(Icons.folder_open),
                  itemTitleBuilder: (String? v) => switch (v) {
                    'mixplorer' => 'MiXplorer',
                    'system' => "Phone's own picker",
                    _ => '69-Material Files',
                  },
                ),
              if (Platform.isAndroid)
                SettingsButton(
                  name: '69- Media Helper settings',
                  icon: const Icon(Icons.tune),
                  action: ServiceHandler.mod69HelperSettings,
                ),
              SettingsToggle(
                value: mod69TabFolders,
                onChanged: (newValue) {
                  setState(() {
                    mod69TabFolders = newValue;
                  });
                },
                title: '69- Save into a folder named after the tab',
                subtitle: const Text('The folder gets the tab\'s search text, e.g. "blue_sky solo"'),
              ),
              SettingsToggle(
                value: (!Platform.isAndroid || extPathOverride.isNotEmpty) && jsonWrite,
                onChanged: (newValue) {
                  setState(() {
                    jsonWrite = newValue;
                  });
                },
                enabled: !Platform.isAndroid || extPathOverride.isNotEmpty,
                title: context.loc.settings.cache.writeImageDataOnSave,
                subtitle: (!Platform.isAndroid || extPathOverride.isNotEmpty)
                    ? const Text('69- Turn off to stop the extra .json file next to every download')
                    : Text(context.loc.settings.cache.requiresCustomStorageDirectory),
              ),
              SettingsButton(
                name: context.loc.settings.cache.setStorageDirectory,
                subtitle: extPathOverride.isEmpty
                    ? null
                    : Text(context.loc.settings.cache.currentPath(path: extPathOverride)),
                icon: const Icon(Icons.folder_outlined),
                action: () async {
                  //String url = await ServiceHandler.setExtDir();

                  if (Platform.isAndroid) {
                    // 69 mod: works with any picker, parent folder asked for when needed
                    final String newPath = await mod69PickFolder(context);
                    if (newPath.isNotEmpty) extPathOverride = newPath;
                    setState(() {});
                    // TODO Store uri in settings and make another button so can set seetings dir and pictures dir
                  } else {
                    // TODO need to update dir picker to work on desktop
                    // String? value;
                    // if(settingsHandler.appMode.value.isDesktop) {
                    //   value = await showDialog(
                    //     context: context,
                    //     builder: (BuildContext context) {
                    //       return Dialog(
                    //         child: SizedBox(
                    //           width: 500,
                    //           child: DirPicker(path),
                    //         ),
                    //       );
                    //     },
                    //   );
                    // } else {
                    // TODO remove this Get
                    //   value = await Get.to(() => DirPicker(path))!;
                    // }
                    // setPath(value ?? "");

                    FlashElements.showSnackbar(
                      context: context,
                      title: Text(
                        context.loc.settings.cache.errorExclamation,
                        style: const TextStyle(fontSize: 20),
                      ),
                      content: Text(
                        context.loc.settings.cache.notAvailableForPlatform,
                        style: const TextStyle(fontSize: 16),
                      ),
                      leadingIcon: Icons.error_outline,
                      leadingIconColor: Colors.red,
                      sideColor: Colors.red,
                    );
                  }
                },
              ),
              if (extPathOverride.isNotEmpty)
                SettingsButton(
                  name: context.loc.settings.cache.resetStorageDirectory,
                  icon: const Icon(Icons.refresh),
                  action: () {
                    setState(() {
                      extPathOverride = '';
                    });
                  },
                ),
              const SettingsButton(name: '', enabled: false),
              SettingsToggle(
                value: thumbnailCache,
                onChanged: (newValue) {
                  setState(() {
                    thumbnailCache = newValue;
                  });
                },
                title: context.loc.settings.cache.cachePreviews,
              ),
              SettingsToggle(
                value: mediaCache,
                onChanged: (newValue) {
                  setState(() {
                    mediaCache = newValue;
                  });
                },
                title: context.loc.settings.cache.cacheMedia,
              ),
              SettingsOptionsList<VideoCacheMode>(
                value: videoCacheMode,
                items: VideoCacheMode.values,
                onChanged: (VideoCacheMode? newValue) {
                  setState(() {
                    videoCacheMode = newValue ?? VideoCacheMode.defaultValue;
                  });
                },
                title: context.loc.settings.cache.videoCacheMode,
                itemTitleBuilder: (e) => e?.locName ?? '',
                trailingIcon: IconButton(
                  icon: const Icon(Icons.help_outline),
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (context) {
                        return SettingsDialog(
                          title: Text(context.loc.settings.cache.videoCacheModesTitle),
                          contentItems: [
                            Text(context.loc.settings.cache.videoCacheModeStream),
                            Text(context.loc.settings.cache.videoCacheModeCache),
                            Text(context.loc.settings.cache.videoCacheModeStreamCache),
                            const Text(''),
                            Text(context.loc.settings.cache.videoCacheNoteEnable),
                            const Text(''),
                            if (PlatformExt.isDesktop) Text(context.loc.settings.cache.videoCacheWarningDesktop),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),
              SettingsDropdown<Duration>(
                value: cacheDuration,
                items: settingsHandler.map['cacheDuration']!['options'],
                onChanged: (Duration? newValue) {
                  setState(() {
                    cacheDuration = newValue ?? settingsHandler.map['cacheDuration']!['default'];
                  });
                },
                title: context.loc.settings.cache.deleteCacheAfter,
                itemTitleBuilder: (Duration? d) {
                  switch (d) {
                    case null:
                      return '';
                    case Duration.zero:
                      return context.loc.settings.cache.neverDeleteDuration;
                    default:
                      return d.format();
                  }
                },
              ),
              SettingsTextInput(
                controller: cacheSizeController,
                title: context.loc.settings.cache.cacheSizeLimit,
                hintText: context.loc.settings.cache.maximumTotalCacheSize,
                inputType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[FilteringTextInputFormatter.digitsOnly],
                resetText: () => settingsHandler.map['cacheSize']!['default']!.toString(),
                numberButtons: true,
                numberStep: 1,
                numberMin: 0,
                numberMax: double.infinity,
              ),
              const SettingsButton(name: '', enabled: false),
              SettingsButton(name: context.loc.settings.cache.cacheStats),
              ...cacheTypes.map(buildCacheButton),
              SettingsButton(
                name: context.loc.settings.cache.clearAllCache,
                icon: Icon(
                  Icons.delete_forever,
                  color: Theme.of(context).colorScheme.error,
                ),
                action: () async {
                  FlashElements.showSnackbar(
                    context: context,
                    position: FlashPosition.top,
                    title: Text(
                      context.loc.settings.cache.cacheCleared,
                      style: const TextStyle(fontSize: 20),
                    ),
                    content: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.loc.settings.cache.clearedCacheCompletely,
                          style: const TextStyle(fontSize: 16),
                        ),
                        Text(
                          context.loc.settings.cache.appRestartRequired,
                          style: const TextStyle(fontSize: 16),
                        ),
                      ],
                    ),
                    leadingIcon: Icons.delete_forever,
                    leadingIconColor: Colors.red,
                    leadingIconSize: 40,
                    sideColor: Colors.yellow,
                  );
                  await imageWriter.deleteCacheFolder('');
                  // await serviceHandler.emptyCache();
                  await getCacheStats(null);
                },
                drawBottomBorder: false,
              ),
              const SettingsButton(name: '', enabled: false),
            ],
          ),
        ),
      ),
    );
  }
}

enum _CacheTypeEnum {
  total,
  favicons,
  thumbnails,
  samples,
  media,
  webView,
  ;

  String get locName {
    switch (this) {
      case total:
        return loc.settings.cache.cacheTypeTotal;
      case favicons:
        return loc.settings.cache.cacheTypeFavicons;
      case thumbnails:
        return loc.settings.cache.cacheTypeThumbnails;
      case samples:
        return loc.settings.cache.cacheTypeSamples;
      case media:
        return loc.settings.cache.cacheTypeMedia;
      case webView:
        return loc.settings.cache.cacheTypeWebView;
    }
  }
}

class _CacheType {
  const _CacheType(
    this.type,
    this.folder,
  );

  final _CacheTypeEnum type;
  final String? folder;
}
