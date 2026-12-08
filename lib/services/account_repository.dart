import '../models/local_account.dart';
import '../models/registration_data.dart';
import 'local_account_service.dart';

class AccountRepositoryException implements Exception {
  final String message;

  const AccountRepositoryException(this.message);

  @override
  String toString() => message;
}

abstract class RegistrationAvailabilityChecker {
  Future<DuplicateAccountFields> checkDuplicateRegistrationFields({
    required String username,
    required String email,
    required String mobileNumber,
  });
}

abstract class AccountRepository {
  Future<LocalAccount?> fetchAccountById(String accountId);

  Future<List<LocalAccount>> searchUsers(String query);

  Future<List<LocalAccount>> fetchRecentUsers({int limit = 10});

  Future<LocalAccount> saveProfessionalRegistration({
    required String accountId,
    required RegistrationData data,
  });

  Future<LocalAccount> upgradeAccountRoles({
    required String accountId,
    required List<AccountRole> targetRoles,
  });

  Future<void> markFaceVerified(String accountId);
}
