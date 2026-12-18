import 'package:freezed_annotation/freezed_annotation.dart';
import 'user_roles.dart';

part 'business_member.freezed.dart';
part 'business_member.g.dart';

@freezed
abstract class BusinessMember with _$BusinessMember {
  const factory BusinessMember({
    required String uid,
    @JsonKey(name: 'business_id') required String businessId,
    // ↓↓ [kept from before] old code, replaced below – safe to delete later
    // [kept from before] required String name,
    // [kept from before] required String email,
    // ↑↑ [kept from before] end
    // required String name,
    // required String email,
    // A member row without name/email (e.g. joined by invite code) made
    // fromJson throw, so the app did not know the member's role: the waiter
    // saw only Home. Empty text instead of a crash.
    @Default('') String name,
    @Default('') String email,
    @JsonKey(name: 'role_value') required String roleValue,
    @JsonKey(name: 'is_active') @Default(true) bool? isActive,
    // ↓↓ [kept from before] old code, replaced below – safe to delete later
    // [kept from before] @JsonKey(name: 'joined_at') required DateTime joinedAt,
    // ↑↑ [kept from before] end
    // @JsonKey(name: 'joined_at') required DateTime joinedAt,
    @JsonKey(name: 'joined_at') DateTime? joinedAt,
  }) = _BusinessMember;
  factory BusinessMember.fromJson(Map<String, dynamic> json) =>
      _$BusinessMemberFromJson(json);
}

extension BusinessMemberX on BusinessMember {
  UserRole get role => UserRole.fromString(roleValue);
  static BusinessMember fromMap(Map<String, dynamic> m) =>
      BusinessMember.fromJson(m);
  Map<String, dynamic> toInsertMap() => {
        'uid': uid,
        'business_id': businessId,
        'name': name,
        'email': email,
        'role_value': roleValue,
        'is_active': isActive
      };
}
