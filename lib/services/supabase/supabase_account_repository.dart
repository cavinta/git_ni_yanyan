import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/local_account.dart';
import '../../models/professional_document.dart';
import '../../models/registration_data.dart';
import '../../utils/philippine_phone_utils.dart';
import '../account_repository.dart';
import '../local_account_service.dart';
import 'supabase_error_mapper.dart';

class SupabaseAccountRepository
    implements RegistrationAvailabilityChecker, AccountRepository {
  static const String fitterDocumentsBucket = 'fitter-documents';

  final SupabaseClient client;

  SupabaseAccountRepository({required this.client});

  @override
  Future<DuplicateAccountFields> checkDuplicateRegistrationFields({
    required String username,
    required String email,
    required String mobileNumber,
  }) async {
    final normalizedUsername = _normalizeUsername(username);
    final trimmedEmail = email.trim().toLowerCase();
    final normalizedMobile =
        PhilippinePhoneUtils.normalizeForStorage(mobileNumber);

    try {
      final raw = await client.rpc(
        'check_registration_availability',
        params: {
          'p_username': normalizedUsername,
          'p_email': trimmedEmail,
          'p_mobile': normalizedMobile,
        },
      );

      final map = raw is Map<String, dynamic>
          ? raw
          : (raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{});

      final usernameTaken = map['username_taken'] == true;
      final emailTaken = map['email_taken'] == true;
      final mobileTaken = map['mobile_taken'] == true;

      return DuplicateAccountFields(
        usernameError: usernameTaken
            ? 'That username is already registered. Please choose another.'
            : null,
        emailError: emailTaken
            ? 'An account with this email address already exists.'
            : null,
        mobileNumberError: mobileTaken
            ? 'An account with this mobile number already exists.'
            : null,
      );
    } on PostgrestException catch (e) {
      throw SupabaseErrorMapper.mapPostgrestException(e);
    } on SocketException {
      throw const AccountRepositoryException(
        'No internet connection. Please check your network and try again.',
      );
    } catch (e) {
      throw AccountRepositoryException(SupabaseErrorMapper.mapGenericError(e));
    }
  }

  @override
  Future<LocalAccount?> fetchAccountById(String accountId) async {
    if (accountId.trim().isEmpty) return null;

    try {
      final profile = await client
          .from('profiles')
          .select()
          .eq('id', accountId)
          .maybeSingle();

      if (profile == null) return null;

      return _fetchAccountFullDetails(profile);
    } on PostgrestException catch (e) {
      throw SupabaseErrorMapper.mapPostgrestException(e);
    } on SocketException {
      throw const AccountRepositoryException(
        'No internet connection. Please check your network and try again.',
      );
    } catch (e) {
      throw AccountRepositoryException(SupabaseErrorMapper.mapGenericError(e));
    }
  }

  @override
  Future<List<LocalAccount>> searchUsers(String query) async {
    if (query.trim().isEmpty) return [];

    try {
      final currentUserId = client.auth.currentUser?.id;
      
      var profileQuery = client
          .from('profiles')
          .select();
      
      if (currentUserId != null) {
        profileQuery = profileQuery.neq('id', currentUserId);
      }
      
      final profiles = await profileQuery
          .or('first_name.ilike.%$query%,last_name.ilike.%$query%,username.ilike.%$query%')
          .limit(20);

      final List<LocalAccount> results = [];
      for (final profile in profiles) {
        final account = await _fetchAccountFullDetails(profile);
        results.add(account);
      }
      return results;
    } on PostgrestException catch (e) {
      throw SupabaseErrorMapper.mapPostgrestException(e);
    } catch (e) {
      throw AccountRepositoryException(SupabaseErrorMapper.mapGenericError(e));
    }
  }

  @override
  Future<List<LocalAccount>> fetchRecentUsers({int limit = 10}) async {
    try {
      final currentUserId = client.auth.currentUser?.id;
      
      var profileQuery = client
          .from('profiles')
          .select();
      
      if (currentUserId != null) {
        profileQuery = profileQuery.neq('id', currentUserId);
      }
      
      final profiles = await profileQuery
          .order('created_at', ascending: false)
          .limit(limit);

      final List<LocalAccount> results = [];
      for (final profile in profiles) {
        final account = await _fetchAccountFullDetails(profile);
        results.add(account);
      }
      return results;
    } on PostgrestException catch (e) {
      throw SupabaseErrorMapper.mapPostgrestException(e);
    } catch (e) {
      throw AccountRepositoryException(SupabaseErrorMapper.mapGenericError(e));
    }
  }

  Future<LocalAccount> _fetchAccountFullDetails(Map<String, dynamic> profile) async {
    final accountId = profile['id'] as String;

    final roleRows = await client
        .from('user_roles')
        .select('role')
        .eq('user_id', accountId);

    final aspirantRow = await client
        .from('aspirant_profiles')
        .select()
        .eq('user_id', accountId)
        .maybeSingle();

    final cyclistRow = await client
        .from('cyclist_profiles')
        .select()
        .eq('user_id', accountId)
        .maybeSingle();

    final fitterRow = await client
        .from('bicycle_fitter_profiles')
        .select()
        .eq('user_id', accountId)
        .maybeSingle();

    final documentRows = await client
        .from('professional_documents')
        .select()
        .eq('user_id', accountId)
        .order('created_at', ascending: true);

    return hydrateAccountFromRows(
      profile: profile,
      roleRows: List<Map<String, dynamic>>.from(roleRows),
      aspirantRow: aspirantRow,
      cyclistRow: cyclistRow,
      fitterRow: fitterRow,
      documentRows: List<Map<String, dynamic>>.from(documentRows),
    );
  }

  static LocalAccount hydrateAccountFromRows({
    required Map<String, dynamic> profile,
    required List<Map<String, dynamic>> roleRows,
    Map<String, dynamic>? aspirantRow,
    Map<String, dynamic>? cyclistRow,
    Map<String, dynamic>? fitterRow,
    List<Map<String, dynamic>> documentRows = const [],
  }) {
    final parsedRoles = <AccountRole>[];
    for (final row in roleRows) {
      final value = row['role'] as String?;
      if (value == null) continue;
      for (final role in AccountRole.values) {
        if (role.apiValue == value && !parsedRoles.contains(role)) {
          parsedRoles.add(role);
        }
      }
    }
    if (parsedRoles.isEmpty) {
      parsedRoles.add(AccountRole.cyclist);
    }

    final orderedRoles = <AccountRole>[
      if (parsedRoles.contains(AccountRole.aspirant)) AccountRole.aspirant,
      if (parsedRoles.contains(AccountRole.cyclist)) AccountRole.cyclist,
      if (parsedRoles.contains(AccountRole.fitter)) AccountRole.fitter,
    ];

    final createdAt =
        DateTime.tryParse(profile['created_at'] as String? ?? '') ??
            DateTime.now();

    final certs = <ProfessionalDocument>[];
    final supporting = <ProfessionalDocument>[];
    for (final doc in documentRows) {
      final model = ProfessionalDocument(
        id: doc['id'] as String?,
        name: doc['file_name'] as String? ?? 'Document',
        storagePath: doc['storage_path'] as String?,
        mimeType: doc['mime_type'] as String?,
        sizeBytes: (doc['size_bytes'] as num?)?.toInt(),
        extension: doc['extension'] as String?,
      );
      final kind = doc['doc_kind'] as String?;
      if (kind == 'supporting') {
        supporting.add(model);
      } else {
        certs.add(model);
      }
    }

    final aspirantProfile = orderedRoles.contains(AccountRole.aspirant)
        ? AspirantProfile(
            createdAt: DateTime.tryParse(
                  aspirantRow?['created_at'] as String? ?? '',
                ) ??
                createdAt,
          )
        : null;

    final cyclistProfile = orderedRoles.contains(AccountRole.cyclist)
        ? CyclistProfile(
            createdAt: DateTime.tryParse(
                  cyclistRow?['created_at'] as String? ?? '',
                ) ??
                createdAt,
          )
        : null;

    final fitterProfile = orderedRoles.contains(AccountRole.fitter)
        ? BicycleFitterProfile(
            professionalDisplayName:
                fitterRow?['professional_display_name'] as String?,
            shopOrBusinessName: fitterRow?['shop_or_business_name'] as String?,
            businessAddress: fitterRow?['business_address'] as String?,
            yearsOfExperience: fitterRow?['years_of_experience'] as String?,
            specialization: fitterRow?['specialization'] as String?,
            certifications: certs,
            supportingDocuments: supporting,
            professionalSubmitted:
                fitterRow?['professional_submitted'] as bool? ?? false,
          )
        : null;

    return LocalAccount(
      id: profile['id'] as String? ?? '',
      roles: orderedRoles,
      firstName: profile['first_name'] as String? ?? '',
      lastName: profile['last_name'] as String? ?? '',
      username: profile['username'] as String? ?? '',
      email: profile['email'] as String? ?? '',
      mobileNumber: profile['mobile_number'] as String? ?? '',
      dateOfBirth:
          DateTime.tryParse(profile['date_of_birth'] as String? ?? '') ??
              DateTime(2000, 1, 1),
      gender: profile['gender'] as String? ?? '',
      createdAt: createdAt,
      loginCount: (profile['login_count'] as num?)?.toInt() ?? 0,
      faceVerifiedAt:
          DateTime.tryParse(profile['face_verified_at'] as String? ?? ''),
      aspirantProfile: aspirantProfile,
      cyclistProfile: cyclistProfile,
      bicycleFitterProfile: fitterProfile,
      professionalDisplayName: fitterProfile?.professionalDisplayName,
      shopOrBusinessName: fitterProfile?.shopOrBusinessName,
      businessAddress: fitterProfile?.businessAddress,
      yearsOfExperience: fitterProfile?.yearsOfExperience,
      specialization: fitterProfile?.specialization,
      certifications: certs,
      supportingDocuments: supporting,
      professionalSubmitted: fitterProfile?.professionalSubmitted ?? false,
    );
  }

  @override
  Future<LocalAccount> saveProfessionalRegistration({
    required String accountId,
    required RegistrationData data,
  }) async {
    final currentUser = client.auth.currentUser;
    if (currentUser == null || currentUser.id != accountId) {
      throw const AccountRepositoryException(
        'Your session is no longer active. Please verify your email or sign in again.',
      );
    }

    final newlyUploadedPaths = <String>[];
    try {
      final uploadedCerts = await _uploadDocumentBatch(
        userId: accountId,
        kind: 'certification',
        documents: data.certifications,
        newlyUploadedPaths: newlyUploadedPaths,
      );
      final uploadedSupporting = await _uploadDocumentBatch(
        userId: accountId,
        kind: 'supporting',
        documents: data.supportingDocuments,
        newlyUploadedPaths: newlyUploadedPaths,
      );

      await client.from('bicycle_fitter_profiles').upsert({
        'user_id': accountId,
        'professional_display_name': data.professionalDisplayName.trim(),
        'shop_or_business_name': data.shopOrBusinessName.trim(),
        'business_address': data.businessAddress.trim(),
        'years_of_experience': data.yearsOfExperience,
        'specialization': data.specialization,
        'professional_submitted': true,
      });

      await client
          .from('professional_documents')
          .delete()
          .eq('user_id', accountId);

      final rowsToInsert = <Map<String, dynamic>>[
        for (final doc in uploadedCerts)
          _toDocumentRow(accountId, 'certification', doc),
        for (final doc in uploadedSupporting)
          _toDocumentRow(accountId, 'supporting', doc),
      ];

      if (rowsToInsert.isNotEmpty) {
        await client.from('professional_documents').insert(rowsToInsert);
      }

      final updated = await fetchAccountById(accountId);
      if (updated == null) {
        throw const AccountRepositoryException(
          'Could not reload your updated professional profile.',
        );
      }
      return updated;
    } on StorageException catch (e) {
      await _cleanupUploadedPaths(newlyUploadedPaths);
      throw SupabaseErrorMapper.mapStorageException(e);
    } on PostgrestException catch (e) {
      await _cleanupUploadedPaths(newlyUploadedPaths);
      throw SupabaseErrorMapper.mapPostgrestException(e);
    } on AccountRepositoryException {
      await _cleanupUploadedPaths(newlyUploadedPaths);
      rethrow;
    } catch (e) {
      await _cleanupUploadedPaths(newlyUploadedPaths);
      throw AccountRepositoryException(SupabaseErrorMapper.mapGenericError(e));
    }
  }

  @override
  Future<LocalAccount> upgradeAccountRoles({
    required String accountId,
    required List<AccountRole> targetRoles,
  }) async {
    if (targetRoles.isEmpty) {
      throw const AccountRepositoryException(
        'At least one account role must be selected.',
      );
    }
    final uniqueTarget = targetRoles.toSet();
    if (uniqueTarget.contains(AccountRole.aspirant) &&
        uniqueTarget.length > 1) {
      throw const AccountRepositoryException(
        'Aspirant accounts cannot be combined with Cyclist or Bicycle Fitter roles.',
      );
    }

    try {
      await client.rpc(
        'upgrade_user_roles',
        params: {
          'p_roles': uniqueTarget.map((r) => r.apiValue).toList(),
        },
      );
      final updated = await fetchAccountById(accountId);
      if (updated == null) {
        throw const AccountRepositoryException(
          'Could not reload your updated account roles.',
        );
      }
      return updated;
    } on PostgrestException catch (e) {
      throw SupabaseErrorMapper.mapPostgrestException(e);
    } catch (e) {
      throw AccountRepositoryException(SupabaseErrorMapper.mapGenericError(e));
    }
  }

  @override
  Future<void> markFaceVerified(String accountId) async {
    try {
      await client
          .from('profiles')
          .update({'face_verified_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', accountId);
    } catch (_) {
      // Face verification is optional during onboarding; avoid blocking progression
      // if network fails right after local ML Kit verification.
    }
  }

  Future<List<ProfessionalDocument>> _uploadDocumentBatch({
    required String userId,
    required String kind,
    required List<ProfessionalDocument> documents,
    required List<String> newlyUploadedPaths,
  }) async {
    final result = <ProfessionalDocument>[];
    for (var i = 0; i < documents.length; i++) {
      final doc = documents[i];
      if (doc.storagePath != null && doc.storagePath!.isNotEmpty) {
        result.add(doc);
        continue;
      }

      final localPath = doc.path;
      if (localPath == null || localPath.trim().isEmpty) {
        throw AccountRepositoryException(
          'File "${doc.name}" is unavailable on disk. Please pick it again.',
        );
      }

      final file = File(localPath);
      if (!await file.exists()) {
        throw AccountRepositoryException(
          'File "${doc.name}" could not be found on this device. Please pick it again.',
        );
      }

      final sanitizedName = _sanitizeFileName(doc.name);
      final timestamp = DateTime.now().microsecondsSinceEpoch;
      final storagePath = '$userId/$kind/${timestamp}_${i}_$sanitizedName';
      final contentType = _inferMimeType(doc);

      await client.storage.from(fitterDocumentsBucket).upload(
            storagePath,
            file,
            fileOptions: FileOptions(
              contentType: contentType,
              upsert: false,
            ),
          );

      newlyUploadedPaths.add(storagePath);
      result.add(
        doc.copyWith(
          storagePath: storagePath,
          mimeType: contentType,
        ),
      );
    }
    return result;
  }

  Future<void> _cleanupUploadedPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await client.storage.from(fitterDocumentsBucket).remove(paths);
    } catch (_) {
      // Best-effort cleanup.
    }
  }

  Map<String, dynamic> _toDocumentRow(
    String userId,
    String kind,
    ProfessionalDocument doc,
  ) {
    return {
      'user_id': userId,
      'doc_kind': kind,
      'file_name': doc.name,
      'storage_path': doc.storagePath ?? doc.path ?? '',
      'mime_type': doc.mimeType ?? _inferMimeType(doc),
      'size_bytes': doc.sizeBytes,
      'extension': doc.extension ?? doc.displayExtension.toLowerCase(),
    };
  }

  static String _inferMimeType(ProfessionalDocument doc) {
    switch (doc.displayExtension) {
      case 'PDF':
        return 'application/pdf';
      case 'PNG':
        return 'image/png';
      case 'JPG':
      case 'JPEG':
        return 'image/jpeg';
      case 'WEBP':
        return 'image/webp';
      case 'HEIC':
        return 'image/heic';
      default:
        return 'application/octet-stream';
    }
  }

  static String _sanitizeFileName(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return cleaned.isEmpty ? 'document' : cleaned;
  }

  static String _normalizeUsername(String raw) {
    final trimmed = raw.trim();
    return trimmed.startsWith('@') ? trimmed.substring(1) : trimmed;
  }
}
