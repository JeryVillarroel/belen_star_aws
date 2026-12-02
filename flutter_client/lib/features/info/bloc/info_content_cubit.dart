import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/info_content_repository.dart';
import '../data/info_content_response.dart';

/// Screen states of the public contact pages (Req 9.11, 9.12, 11.2).
enum InfoContentStatus {
  /// First request in flight, nothing to show yet.
  loading,

  /// Fresh data (network or cache no older than 5 minutes).
  loaded,

  /// Request failed; stored data is shown with its [InfoContentState.cachedAt].
  errorWithCache,

  /// Request failed and nothing is stored; the Built_In_Fallback is shown.
  errorWithFallback,
}

class InfoContentState extends Equatable {
  const InfoContentState({
    this.status = InfoContentStatus.loading,
    this.content,
    this.cachedAt,
    this.country,
    this.lang,
  });

  final InfoContentStatus status;
  final InfoContentResponse? content;

  /// Set for [InfoContentStatus.errorWithCache] and [InfoContentStatus.loaded].
  final DateTime? cachedAt;
  final String? country;
  final String? lang;

  @override
  List<Object?> get props => [status, content, cachedAt, country, lang];
}

class InfoContentCubit extends Cubit<InfoContentState> {
  InfoContentCubit(this._repo) : super(const InfoContentState());

  final InfoContentRepository _repo;

  String? _country;
  String? _lang;
  int _generation = 0;

  /// Loads contact data for [country] (ISO code, null for all) in [lang].
  Future<void> fetch({String? country, String? lang}) async {
    _country = country;
    _lang = lang;
    await _load();
  }

  /// Repeats the last [fetch].
  Future<void> retry() => _load();

  Future<void> _load() async {
    final int gen = ++_generation;
    final String? country = _country;
    final String? lang = _lang;
    final InfoContentState previous = state;
    emit(
      InfoContentState(
        status: InfoContentStatus.loading,
        content: previous.content,
        country: country,
        lang: lang,
      ),
    );
    final InfoContentResult result = await _repo.fetch(
      countryCode: country,
      lang: lang,
    );
    if (isClosed || gen != _generation) return; // a newer request supersedes
    emit(
      InfoContentState(
        status: switch (result.source) {
          InfoContentSource.fresh => InfoContentStatus.loaded,
          InfoContentSource.staleCache => InfoContentStatus.errorWithCache,
          InfoContentSource.builtInFallback =>
            InfoContentStatus.errorWithFallback,
        },
        content: result.content,
        cachedAt: result.cachedAt,
        country: country,
        lang: lang,
      ),
    );
  }
}
