import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileRepository {
  ProfileRepository(this.client);
  final SupabaseClient client;

  static const maxAvatarBytes = 2 * 1024 * 1024;

  StorageFileApi get _bucket => client.storage.from('rota-avatars');
  String get _path => '${client.auth.currentUser!.id}/avatar';

  Future<String> changeName(String name) =>
      client.rpc<String>('update_own_profile_name', params: {'p_name': name});

  Future<Uint8List?> avatar() async {
    final path = _path;
    if (!await _bucket.exists(path)) return null;
    return _bucket.download(
      path,
      cacheNonce: DateTime.now().microsecondsSinceEpoch.toString(),
    );
  }

  Future<void> saveAvatar(Uint8List bytes, String mime) async {
    await _bucket.uploadBinary(
      _path,
      bytes,
      fileOptions: FileOptions(
        contentType: mime,
        upsert: true,
        cacheControl: '0',
      ),
    );
  }

  Future<void> removeAvatar() async {
    await _bucket.remove([_path]);
  }

  Future<void> changePassword(String current, String next) async {
    final auth = client.auth;
    final user = auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) {
      throw const AuthException('Sessão de e-mail indisponível.');
    }
    // Reverify even on projects that have not enabled the Auth setting
    // requiring current_password on the update endpoint.
    final verified = await auth.signInWithPassword(
      email: email,
      password: current,
    );
    if (verified.user?.id != user.id || auth.currentUser?.id != user.id) {
      throw const AuthException('Sessão alterada durante a verificação.');
    }
    await auth.updateUser(
      UserAttributes(password: next, currentPassword: current),
    );
  }
}

String? avatarMime(Uint8List bytes) {
  if (bytes.isEmpty || bytes.length > ProfileRepository.maxAvatarBytes) {
    return null;
  }
  bool startsAt(int offset, List<int> signature) {
    if (bytes.length < offset + signature.length) return false;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[offset + i] != signature[i]) return false;
    }
    return true;
  }

  if (startsAt(0, const [0xff, 0xd8, 0xff])) return 'image/jpeg';
  if (startsAt(0, const [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])) {
    return 'image/png';
  }
  if (startsAt(0, const [0x52, 0x49, 0x46, 0x46]) &&
      startsAt(8, const [0x57, 0x45, 0x42, 0x50])) {
    return 'image/webp';
  }
  return null;
}
