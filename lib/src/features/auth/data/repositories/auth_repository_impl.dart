import 'package:grid_app/src/core/error/result.dart';
import 'package:grid_app/src/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:grid_app/src/features/auth/domain/repositories/auth_repository.dart';

/// Concrete implementation of [AuthRepository] delegating to the
/// remote data source. This layer can be extended to add caching,
/// offline queue, or multi-provider auth merging.
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({AuthRemoteDataSource? dataSource})
      : _dataSource = dataSource ?? AuthRemoteDataSource();

  final AuthRemoteDataSource _dataSource;

  @override
  Future<Result<String>> signInWithPassword({
    required String email,
    required String password,
  }) =>
      _dataSource.signInWithPassword(email: email, password: password);

  @override
  Future<Result<String>> signUp({
    required String email,
    required String password,
  }) =>
      _dataSource.signUp(email: email, password: password);

  @override
  Future<Result<void>> signOut() => _dataSource.signOut();

  @override
  Stream<bool> get onAuthStateChanged => _dataSource.onAuthStateChanged;

  @override
  String? get currentUserId => _dataSource.currentUserId;

  @override
  String? get currentUserEmail => _dataSource.currentUserEmail;
}
