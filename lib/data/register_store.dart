import 'package:flutter/foundation.dart';

import '../domain/alerts.dart';
import '../domain/container_record.dart';
import '../domain/day.dart';
import '../domain/dispute.dart';
import '../domain/money.dart';
import '../domain/register.dart';
import 'register_repository.dart';

/// Holds the register the app is showing and writes every change straight to
/// the phone. The counting lives in `lib/domain`; this class only decides when
/// to save, where ids come from, and what "today" is.
class RegisterStore extends ChangeNotifier {
  RegisterStore(this._repository, {Day Function()? today})
    : _register = _repository.load(),
      _today = today ?? (() => Day.of(DateTime.now()));

  final RegisterRepository _repository;
  final Day Function() _today;

  Register _register;
  Register get register => _register;

  Day get today => _today();

  bool get isPersistent => _repository.isPersistent;

  String? _saveError;

  /// Set when the last write could not be stored, so the UI says so instead
  /// of pretending the record is safe.
  String? get saveError => _saveError;

  int _sequence = 0;

  /// Unique within one phone's register: the clock plus a counter.
  String newId(String prefix) {
    _sequence++;
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return '$prefix-$stamp-$_sequence';
  }

  Future<void> _commit(Register next) async {
    _register = next;
    notifyListeners();
    final ok = await _repository.save(next);
    final error = ok ? null : 'This phone would not store the last change.';
    if (error != _saveError) {
      _saveError = error;
      notifyListeners();
    }
  }

  /// Saves a container if it is valid; returns its problems otherwise.
  Future<List<String>> saveContainer(ContainerRecord record) async {
    final problems = record.problems();
    if (problems.isNotEmpty) return problems;
    await _commit(_register.withContainer(record));
    return const [];
  }

  Future<void> deleteContainer(String id) =>
      _commit(_register.withoutContainer(id));

  /// Saves a dispute if it is valid; returns its problems otherwise.
  Future<List<String>> saveDispute(Dispute dispute) async {
    final problems = dispute.problems();
    if (problems.isNotEmpty) return problems;
    await _commit(_register.withDispute(dispute));
    return const [];
  }

  Future<void> deleteDispute(String id) =>
      _commit(_register.withoutDispute(id));

  Future<void> setBusinessName(String name) =>
      _commit(_register.copyWith(businessName: name.trim()));

  Future<void> setDefaultCurrency(Currency currency) =>
      _commit(_register.copyWith(defaultCurrency: currency));

  /// Saves alert settings if they make sense; returns their problems otherwise.
  Future<List<String>> setAlertSettings(AlertSettings settings) async {
    final problems = settings.problems();
    if (problems.isNotEmpty) return problems;
    await _commit(_register.copyWith(settings: settings));
    return const [];
  }

  /// Empties the register on this phone. There is no other copy, so the
  /// caller confirms first.
  Future<void> deleteEverything() async {
    await _repository.clear();
    _register = Register.empty;
    notifyListeners();
  }
}
