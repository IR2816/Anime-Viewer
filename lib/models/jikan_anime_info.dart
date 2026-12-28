class JikanAnimeInfo {
  final int malId;
  final String? url;
  final String title;
  final String? titleEnglish;
  final String? titleJapanese;
  final String imageUrl;
  final String? largeImageUrl;
  final String? trailerYoutubeId;
  final String? trailerUrl;
  final String? trailerEmbedUrl;
  final double? score;
  final int? scoredBy;
  final int? rank;
  final int? popularity;
  final int? members;
  final int? favorites;
  final String? synopsis;
  final String? background;
  final String? season;
  final int? year;
  final String? broadcast;
  final String? source;
  final String? type;
  final int? episodes;
  final String? status;
  final String? duration;
  final String? rating;
  final List<String> studios;
  final List<String> producers;
  final List<String> genres;
  final List<String> themes;
  final List<String> openings;
  final List<String> endings;

  const JikanAnimeInfo({
    required this.malId,
    this.url,
    required this.title,
    this.titleEnglish,
    this.titleJapanese,
    required this.imageUrl,
    this.largeImageUrl,
    this.trailerYoutubeId,
    this.trailerUrl,
    this.trailerEmbedUrl,
    this.score,
    this.scoredBy,
    this.rank,
    this.popularity,
    this.members,
    this.favorites,
    this.synopsis,
    this.background,
    this.season,
    this.year,
    this.broadcast,
    this.source,
    this.type,
    this.episodes,
    this.status,
    this.duration,
    this.rating,
    this.studios = const [],
    this.producers = const [],
    this.genres = const [],
    this.themes = const [],
    this.openings = const [],
    this.endings = const [],
  });

  String get displayTitle =>
      (titleEnglish != null && titleEnglish!.trim().isNotEmpty)
      ? titleEnglish!
      : title;

  String get bestImageUrl => largeImageUrl ?? imageUrl;

  factory JikanAnimeInfo.fromJson(Map<String, dynamic> json) {
    final images = json['images'] as Map<String, dynamic>?;
    final jpg = images?['jpg'] as Map<String, dynamic>?;
    final webp = images?['webp'] as Map<String, dynamic>?;

    final imgUrl =
        jpg?['image_url']?.toString() ??
        webp?['image_url']?.toString() ??
        json['image_url']?.toString() ??
        '';

    final largeImgUrl =
        jpg?['large_image_url']?.toString() ??
        webp?['large_image_url']?.toString();

    final trailer = json['trailer'] as Map<String, dynamic>?;

    List<String> extractNames(dynamic list) {
      if (list is! List) return const [];
      final result = <String>[];
      for (final item in list) {
        if (item is Map && item['name'] != null) {
          result.add(item['name'].toString());
        } else if (item is String) {
          result.add(item);
        }
      }
      return result;
    }

    final themeData = json['theme'] as Map<String, dynamic>?;
    final openingsList = <String>[];
    if (themeData?['openings'] is List) {
      for (final op in themeData!['openings']) {
        if (op != null) openingsList.add(op.toString());
      }
    }
    final endingsList = <String>[];
    if (themeData?['endings'] is List) {
      for (final ed in themeData!['endings']) {
        if (ed != null) endingsList.add(ed.toString());
      }
    }

    final scoreVal = json['score'];
    final double? parsedScore = scoreVal is num
        ? scoreVal.toDouble()
        : double.tryParse(scoreVal?.toString() ?? '');

    final rankVal = json['rank'];
    final int? parsedRank = rankVal is num
        ? rankVal.toInt()
        : int.tryParse(rankVal?.toString() ?? '');

    final popVal = json['popularity'];
    final int? parsedPopularity = popVal is num
        ? popVal.toInt()
        : int.tryParse(popVal?.toString() ?? '');

    final broadcastData = json['broadcast'];
    final String? broadcastStr = broadcastData is Map
        ? broadcastData['string']?.toString()
        : broadcastData?.toString();

    return JikanAnimeInfo(
      malId: json['mal_id'] is num
          ? (json['mal_id'] as num).toInt()
          : int.tryParse(json['mal_id']?.toString() ?? '0') ?? 0,
      url: json['url']?.toString(),
      title: json['title']?.toString() ?? 'Anime Tanpa Judul',
      titleEnglish: json['title_english']?.toString(),
      titleJapanese: json['title_japanese']?.toString(),
      imageUrl: imgUrl,
      largeImageUrl: largeImgUrl,
      trailerYoutubeId: trailer?['youtube_id']?.toString(),
      trailerUrl: trailer?['url']?.toString(),
      trailerEmbedUrl: trailer?['embed_url']?.toString(),
      score: parsedScore,
      scoredBy: json['scored_by'] is num
          ? (json['scored_by'] as num).toInt()
          : int.tryParse(json['scored_by']?.toString() ?? ''),
      rank: parsedRank,
      popularity: parsedPopularity,
      members: json['members'] is num
          ? (json['members'] as num).toInt()
          : int.tryParse(json['members']?.toString() ?? ''),
      favorites: json['favorites'] is num
          ? (json['favorites'] as num).toInt()
          : int.tryParse(json['favorites']?.toString() ?? ''),
      synopsis: json['synopsis']?.toString(),
      background: json['background']?.toString(),
      season: json['season']?.toString(),
      year: json['year'] is num
          ? (json['year'] as num).toInt()
          : int.tryParse(json['year']?.toString() ?? ''),
      broadcast: broadcastStr,
      source: json['source']?.toString(),
      type: json['type']?.toString(),
      episodes: json['episodes'] is num
          ? (json['episodes'] as num).toInt()
          : int.tryParse(json['episodes']?.toString() ?? ''),
      status: json['status']?.toString(),
      duration: json['duration']?.toString(),
      rating: json['rating']?.toString(),
      studios: extractNames(json['studios']),
      producers: extractNames(json['producers']),
      genres: extractNames(json['genres']),
      themes: extractNames(json['themes']),
      openings: openingsList,
      endings: endingsList,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'mal_id': malId,
      'url': url,
      'title': title,
      'title_english': titleEnglish,
      'title_japanese': titleJapanese,
      'image_url': imageUrl,
      'large_image_url': largeImageUrl,
      'trailer_youtube_id': trailerYoutubeId,
      'trailer_url': trailerUrl,
      'trailer_embed_url': trailerEmbedUrl,
      'score': score,
      'scored_by': scoredBy,
      'rank': rank,
      'popularity': popularity,
      'members': members,
      'favorites': favorites,
      'synopsis': synopsis,
      'background': background,
      'season': season,
      'year': year,
      'broadcast': broadcast,
      'source': source,
      'type': type,
      'episodes': episodes,
      'status': status,
      'duration': duration,
      'rating': rating,
      'studios': studios,
      'producers': producers,
      'genres': genres,
      'themes': themes,
      'openings': openings,
      'endings': endings,
    };
  }
}

class JikanCharacter {
  final int malId;
  final String name;
  final String imageUrl;
  final String role;
  final String? voiceActorName;
  final String? voiceActorLanguage;
  final String? voiceActorImageUrl;

  const JikanCharacter({
    required this.malId,
    required this.name,
    required this.imageUrl,
    required this.role,
    this.voiceActorName,
    this.voiceActorLanguage,
    this.voiceActorImageUrl,
  });

  factory JikanCharacter.fromJson(Map<String, dynamic> json) {
    final character = json['character'] as Map<String, dynamic>? ?? {};
    final charImages = character['images'] as Map<String, dynamic>?;
    final charJpg = charImages?['jpg'] as Map<String, dynamic>?;
    final charWebp = charImages?['webp'] as Map<String, dynamic>?;

    final charImgUrl =
        charJpg?['image_url']?.toString() ??
        charWebp?['image_url']?.toString() ??
        '';

    String? vaName;
    String? vaLang;
    String? vaImgUrl;

    final voiceActors = json['voice_actors'];
    if (voiceActors is List && voiceActors.isNotEmpty) {
      // Prioritize Japanese seiyuu
      Map<String, dynamic>? chosenVa;
      for (final va in voiceActors) {
        if (va is Map &&
            va['language']?.toString().toLowerCase() == 'japanese') {
          chosenVa = Map<String, dynamic>.from(va);
          break;
        }
      }
      chosenVa ??= (voiceActors.first is Map
          ? Map<String, dynamic>.from(voiceActors.first as Map)
          : null);

      if (chosenVa != null) {
        final person = chosenVa['person'] as Map<String, dynamic>? ?? {};
        vaName = person['name']?.toString();
        vaLang = chosenVa['language']?.toString();
        final vaImages = person['images'] as Map<String, dynamic>?;
        final vaJpg = vaImages?['jpg'] as Map<String, dynamic>?;
        vaImgUrl = vaJpg?['image_url']?.toString();
      }
    }

    return JikanCharacter(
      malId: character['mal_id'] is num
          ? (character['mal_id'] as num).toInt()
          : int.tryParse(character['mal_id']?.toString() ?? '0') ?? 0,
      name: character['name']?.toString() ?? 'Karakter',
      imageUrl: charImgUrl,
      role: json['role']?.toString() ?? 'Supporting',
      voiceActorName: vaName,
      voiceActorLanguage: vaLang,
      voiceActorImageUrl: vaImgUrl,
    );
  }
}
