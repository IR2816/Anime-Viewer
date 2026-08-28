/// Represents a single anime card item in feeds, search, and lists
class AnimeItem {
  final String title;
  final String poster;
  final String animeId;
  final String? href;
  final String? episodes;
  final String? releaseDay;
  final String? latestReleaseDate;
  final String? score;
  final String? type;
  final String? status;
  final String? directEpisodeId;
  final String provider;

  AnimeItem({
    required this.title,
    required this.poster,
    required this.animeId,
    this.href,
    this.episodes,
    this.releaseDay,
    this.latestReleaseDate,
    this.score,
    this.type,
    this.status,
    this.directEpisodeId,
    this.provider = 'otakudesu',
  });

  factory AnimeItem.fromJson(
    Map<String, dynamic> json, {
    String provider = 'otakudesu',
  }) {
    // Handling various formats from different endpoints
    String id =
        json['animeId']?.toString() ??
        json['id']?.toString() ??
        json['slug']?.toString() ??
        '';

    // Fallback if animeId is empty, try extract from href
    if (id.isEmpty && json['href'] != null) {
      final parts = json['href'].toString().split('/');
      id = parts.isNotEmpty ? parts.last : '';
    }

    return AnimeItem(
      title:
          json['title']?.toString() ??
          json['name']?.toString() ??
          'Unknown Anime',
      poster:
          json['poster']?.toString() ??
          json['thumb']?.toString() ??
          json['image']?.toString() ??
          json['thumbnail']?.toString() ??
          '',
      animeId: id,
      href: json['href']?.toString() ?? json['url']?.toString(),
      episodes:
          json['episodes']?.toString() ??
          json['eps']?.toString() ??
          json['episode']?.toString() ??
          json['totalEpisodes']?.toString(),
      releaseDay: json['releaseDay']?.toString() ?? json['day']?.toString(),
      latestReleaseDate:
          json['latestReleaseDate']?.toString() ??
          json['lastReleaseDate']?.toString() ??
          json['releaseDate']?.toString() ??
          json['date']?.toString() ??
          json['release_time']?.toString() ??
          json['time']?.toString(),
      score: json['score']?.toString() ?? json['rating']?.toString(),
      type: json['type']?.toString(),
      status: json['status']?.toString(),
      directEpisodeId: json['directEpisodeId']?.toString(),
      provider: json['provider']?.toString() ?? provider,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'poster': poster,
      'animeId': animeId,
      'href': href,
      'episodes': episodes,
      'releaseDay': releaseDay,
      'latestReleaseDate': latestReleaseDate,
      'score': score,
      'type': type,
      'status': status,
      'directEpisodeId': directEpisodeId,
      'provider': provider,
    };
  }
}

/// Detailed metadata of an Anime
class AnimeDetail {
  final String title;
  final String? japaneseTitle;
  final String poster;
  final String? score;
  final String? producers;
  final String? type;
  final String? status;
  final String? totalEpisodes;
  final String? duration;
  final String? releaseDate;
  final String? studio;
  final List<String> genres;
  final String synopsis;
  final List<EpisodeItem> episodeList;
  final List<AnimeItem> recommendedAnimeList;
  final String animeId;
  final String provider;

  AnimeDetail({
    required this.title,
    this.japaneseTitle,
    required this.poster,
    this.score,
    this.producers,
    this.type,
    this.status,
    this.totalEpisodes,
    this.duration,
    this.releaseDate,
    this.studio,
    required this.genres,
    required this.synopsis,
    required this.episodeList,
    required this.recommendedAnimeList,
    required this.animeId,
    this.provider = 'otakudesu',
  });

  factory AnimeDetail.fromJson(
    Map<String, dynamic> json,
    String animeId, {
    String provider = 'otakudesu',
  }) {
    // Parse synopsis which can be a map with paragraphs or a plain string
    String synText = '';
    if (json['synopsis'] is Map) {
      final synMap = json['synopsis'] as Map<String, dynamic>;
      if (synMap['paragraphs'] is List) {
        synText = (synMap['paragraphs'] as List).join('\n\n');
      }
    } else if (json['synopsis'] is String) {
      synText = json['synopsis'];
    }

    // Parse genres
    List<String> parsedGenres = [];
    if (json['genreList'] is List) {
      for (var g in json['genreList']) {
        if (g is Map && g['title'] != null) {
          parsedGenres.add(g['title'].toString());
        } else if (g is String) {
          parsedGenres.add(g);
        }
      }
    } else if (json['genres'] is List) {
      for (var g in json['genres']) {
        if (g is Map && g['title'] != null) {
          parsedGenres.add(g['title'].toString());
        } else if (g is String) {
          parsedGenres.add(g);
        }
      }
    }

    // Parse episode list
    List<EpisodeItem> eps = [];
    if (json['episodeList'] is List) {
      for (var epJson in json['episodeList']) {
        if (epJson is Map<String, dynamic>) {
          eps.add(
            EpisodeItem.fromJson(epJson, animeId: animeId, provider: provider),
          );
        }
      }
    }

    // Parse recommended anime list
    List<AnimeItem> recs = [];
    if (json['recommendedAnimeList'] is List) {
      for (var rec in json['recommendedAnimeList']) {
        if (rec is Map<String, dynamic>) {
          recs.add(AnimeItem.fromJson(rec, provider: provider));
        }
      }
    }

    return AnimeDetail(
      title: json['title']?.toString() ?? 'Unknown Anime',
      japaneseTitle:
          json['japaneseTitle']?.toString() ?? json['japanese']?.toString(),
      poster:
          json['poster']?.toString() ??
          json['thumb']?.toString() ??
          json['image']?.toString() ??
          json['thumbnail']?.toString() ??
          '',
      score: json['score']?.toString() ?? json['rating']?.toString(),
      producers: json['producers']?.toString(),
      type: json['type']?.toString(),
      status: json['status']?.toString(),
      totalEpisodes:
          json['totalEpisodes']?.toString() ?? json['episodes']?.toString(),
      duration: json['duration']?.toString(),
      releaseDate: json['releaseDate']?.toString(),
      studio: json['studio']?.toString(),
      genres: parsedGenres,
      synopsis: synText,
      episodeList: eps,
      recommendedAnimeList: recs,
      animeId: animeId,
      provider: provider,
    );
  }
}

/// Episode representation
class EpisodeItem {
  final String title;
  final int? eps;
  final String? date;
  final String episodeId;
  final String? href;
  final String? animeId;
  final String provider;

  EpisodeItem({
    required this.title,
    this.eps,
    this.date,
    required this.episodeId,
    this.href,
    this.animeId,
    this.provider = 'otakudesu',
  });

  factory EpisodeItem.fromJson(
    Map<String, dynamic> json, {
    String? animeId,
    String provider = 'otakudesu',
  }) {
    int? parsedEps;
    final rawEpisodeNumber = json['eps'] ?? json['episode'] ?? json['num'];
    if (rawEpisodeNumber != null) {
      parsedEps = int.tryParse(rawEpisodeNumber.toString());
    }

    String id =
        json['episodeId']?.toString() ??
        json['slug']?.toString() ??
        json['id']?.toString() ??
        '';

    if (id.isEmpty && json['href'] != null) {
      final parts = json['href'].toString().split('/');
      id = parts.isNotEmpty ? parts.last : '';
    }

    return EpisodeItem(
      title: json['title']?.toString() ?? json['name']?.toString() ?? 'Episode',
      eps: parsedEps,
      date: json['date']?.toString() ?? json['releaseDate']?.toString(),
      episodeId: id,
      href:
          json['href']?.toString() ??
          json['url']?.toString() ??
          json['link']?.toString(),
      animeId: animeId,
      provider: provider,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'eps': eps,
      'date': date,
      'episodeId': episodeId,
      'href': href,
      'animeId': animeId,
      'provider': provider,
    };
  }
}

/// Streaming and server data for a given episode
class EpisodeStreamData {
  final String title;
  final String? defaultStreamingUrl;
  final String? streamUrl;
  final List<StreamQuality> qualities;
  final List<StreamQuality> downloadQualities;
  final List<EpisodeItem> episodeList;
  final List<String> genres;
  final String episodeId;
  final String provider;

  EpisodeStreamData({
    required this.title,
    this.defaultStreamingUrl,
    this.streamUrl,
    required this.qualities,
    this.downloadQualities = const [],
    required this.episodeList,
    required this.genres,
    required this.episodeId,
    this.provider = 'otakudesu',
  });

  factory EpisodeStreamData.fromJson(
    Map<String, dynamic> json,
    String episodeId, {
    String provider = 'otakudesu',
  }) {
    List<StreamQuality> qList = [];

    if (json['server'] is Map && (json['server'] as Map)['qualities'] is List) {
      for (var q in (json['server']['qualities'] as List)) {
        if (q is Map<String, dynamic>) {
          qList.add(StreamQuality.fromJson(q));
        }
      }
    }

    List<StreamQuality> downloadList = [];
    if (json['downloadServer'] is Map &&
        (json['downloadServer'] as Map)['qualities'] is List) {
      for (var q in (json['downloadServer']['qualities'] as List)) {
        if (q is Map<String, dynamic>) {
          downloadList.add(StreamQuality.fromJson(q));
        }
      }
    }

    List<EpisodeItem> eps = [];
    if (json['episodeList'] is List) {
      for (var ep in json['episodeList']) {
        if (ep is Map<String, dynamic>) {
          eps.add(EpisodeItem.fromJson(ep, provider: provider));
        }
      }
    }

    List<String> genreList = [];
    if (json['genreList'] is List) {
      for (var g in json['genreList']) {
        if (g is Map && g['title'] != null) {
          genreList.add(g['title'].toString());
        } else if (g is String) {
          genreList.add(g);
        }
      }
    }

    return EpisodeStreamData(
      title: json['title']?.toString() ?? 'Episode Streaming',
      defaultStreamingUrl: json['defaultStreamingUrl']?.toString(),
      streamUrl:
          json['streamUrl']?.toString() ?? json['stream_url']?.toString(),
      qualities: qList,
      downloadQualities: downloadList,
      episodeList: eps,
      genres: genreList,
      episodeId: episodeId,
      provider: provider,
    );
  }
}

/// Stream quality group (e.g. 720p, 480p, 360p)
class StreamQuality {
  final String title;
  final List<StreamServer> serverList;

  StreamQuality({required this.title, required this.serverList});

  factory StreamQuality.fromJson(Map<String, dynamic> json) {
    List<StreamServer> sList = [];
    if (json['serverList'] is List) {
      for (var s in json['serverList']) {
        if (s is Map<String, dynamic>) {
          sList.add(StreamServer.fromJson(s));
        }
      }
    }
    return StreamQuality(
      title: json['title']?.toString() ?? 'Default',
      serverList: sList,
    );
  }
}

/// Single server link or server ID
class StreamServer {
  final String title;
  final String serverId;
  final String? href;
  final String? directUrl;

  StreamServer({
    required this.title,
    required this.serverId,
    this.href,
    this.directUrl,
  });

  factory StreamServer.fromJson(Map<String, dynamic> json) {
    return StreamServer(
      title: json['title']?.toString().trim() ?? 'Server',
      serverId: json['serverId']?.toString() ?? '',
      href: json['href']?.toString(),
      directUrl: json['url']?.toString() ?? json['embed']?.toString(),
    );
  }
}

/// Schedule for a day
class ScheduleDay {
  final String day;
  final List<AnimeItem> animeList;

  ScheduleDay({required this.day, required this.animeList});

  factory ScheduleDay.fromJson(
    Map<String, dynamic> json, {
    String provider = 'otakudesu',
  }) {
    List<AnimeItem> items = [];
    final rawAnimeList = json['animeList'] ?? json['anime_list'];
    if (rawAnimeList is List) {
      for (var item in rawAnimeList) {
        if (item is Map<String, dynamic>) {
          items.add(AnimeItem.fromJson(item, provider: provider));
        }
      }
    }
    return ScheduleDay(
      day: json['day']?.toString() ?? json['releaseDay']?.toString() ?? 'Hari',
      animeList: items,
    );
  }
}

/// Genre item
class GenreItem {
  final String title;
  final String genreId;
  final String? href;

  GenreItem({required this.title, required this.genreId, this.href});

  factory GenreItem.fromJson(Map<String, dynamic> json) {
    return GenreItem(
      title: json['title']?.toString() ?? json['name']?.toString() ?? '',
      genreId:
          json['genreId']?.toString() ??
          json['slug']?.toString() ??
          json['id']?.toString() ??
          '',
      href: json['href']?.toString(),
    );
  }
}

/// Watch history item for storage
class WatchHistoryItem {
  final String animeId;
  final String episodeId;
  final String animeTitle;
  final String episodeTitle;
  final String poster;
  final int watchedTimestamp;
  final double progress; // 0.0 to 1.0
  final int watchedDurationSeconds;
  final int totalDurationSeconds;
  final String provider;

  WatchHistoryItem({
    required this.animeId,
    required this.episodeId,
    required this.animeTitle,
    required this.episodeTitle,
    required this.poster,
    required this.watchedTimestamp,
    this.progress = 0.0,
    this.watchedDurationSeconds = 0,
    this.totalDurationSeconds = 0,
    this.provider = 'otakudesu',
  });

  bool get isCompleted => progress >= 0.9;

  factory WatchHistoryItem.fromJson(Map<String, dynamic> json) {
    return WatchHistoryItem(
      animeId: json['animeId'] ?? '',
      episodeId: json['episodeId'] ?? '',
      animeTitle: json['animeTitle'] ?? '',
      episodeTitle: json['episodeTitle'] ?? '',
      poster: json['poster'] ?? '',
      watchedTimestamp: json['watchedTimestamp'] ?? 0,
      progress: (json['progress'] as num?)?.toDouble() ?? 0.0,
      watchedDurationSeconds:
          (json['watchedDurationSeconds'] as num?)?.toInt() ?? 0,
      totalDurationSeconds:
          (json['totalDurationSeconds'] as num?)?.toInt() ?? 0,
      provider: json['provider'] ?? 'otakudesu',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'animeId': animeId,
      'episodeId': episodeId,
      'animeTitle': animeTitle,
      'episodeTitle': episodeTitle,
      'poster': poster,
      'watchedTimestamp': watchedTimestamp,
      'progress': progress,
      'watchedDurationSeconds': watchedDurationSeconds,
      'totalDurationSeconds': totalDurationSeconds,
      'provider': provider,
    };
  }
}
