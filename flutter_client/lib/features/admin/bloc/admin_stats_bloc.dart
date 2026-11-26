import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:belen_star/core/models/admin_models.dart';
import 'package:belen_star/core/network/failure.dart';
import 'package:belen_star/core/validation/date_range.dart';
import 'package:belen_star/features/admin/data/admin_repository.dart';

sealed class AdminStatsEvent extends Equatable {
  const AdminStatsEvent();
  @override
  List<Object?> get props => const [];
}

/// Loads the current range.
class AdminStatsLoaded extends AdminStatsEvent {
  const AdminStatsLoaded();
}

class AdminStatsRangeChanged extends AdminStatsEvent {
  const AdminStatsRangeChanged(this.range);
  final DateRange range;
  @override
  List<Object?> get props => [range];
}

enum AdminStatsStatus { loading, loaded, failure }

class AdminStatsState extends Equatable {
  const AdminStatsState({
    required this.range,
    this.status = AdminStatsStatus.loading,
    this.stats,
    this.rangeError,
    this.failure,
  });

  final DateRange range;
  final AdminStatsStatus status;
  final AdminStats? stats;

  /// `ValidationCode.rangeOrder` or `rangeTooLong`; the API is not called.
  final String? rangeError;
  final Failure? failure;

  AdminStatsState copyWith({
    DateRange? range,
    AdminStatsStatus? status,
    AdminStats? Function()? stats,
    String? Function()? rangeError,
    Failure? Function()? failure,
  }) =>
      AdminStatsState(
        range: range ?? this.range,
        status: status ?? this.status,
        stats: stats != null ? stats() : this.stats,
        rangeError: rangeError != null ? rangeError() : this.rangeError,
        failure: failure != null ? failure() : this.failure,
      );

  @override
  List<Object?> get props => [range, status, stats, rangeError, failure];
}

/// Global statistics, or statistics of one user when [userSub] is set
/// (Req 15.7 to 15.9). Default range: the last 30 days.
class AdminStatsBloc extends Bloc<AdminStatsEvent, AdminStatsState> {
  AdminStatsBloc(this._repo, {this.userSub, DateTime? today})
      : super(AdminStatsState(
            range: DateRange.defaultRange(today ?? DateTime.now()))) {
    on<AdminStatsLoaded>((e, emit) => _fetch(state.range, emit));
    on<AdminStatsRangeChanged>((e, emit) {
      final error = e.range.validate();
      if (error != null) {
        // Field error, no API call (Req 15.9).
        emit(state.copyWith(range: e.range, rangeError: () => error));
        return Future<void>.value();
      }
      return _fetch(e.range, emit);
    });
  }

  final AdminRepository _repo;
  final String? userSub;

  Future<void> _fetch(DateRange range, Emitter<AdminStatsState> emit) async {
    final next = state.copyWith(
      range: range,
      status: AdminStatsStatus.loading,
      rangeError: () => null,
      failure: () => null,
    );
    emit(next);
    try {
      final stats = await _repo.stats(range, userSub: userSub);
      emit(next.copyWith(
          status: AdminStatsStatus.loaded, stats: () => stats));
    } on Failure catch (f) {
      emit(next.copyWith(status: AdminStatsStatus.failure, failure: () => f));
    }
  }
}
