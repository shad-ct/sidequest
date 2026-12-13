import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth.dart';

final authUserIdProvider = Provider<String?>((ref) => ref.watch(authControllerProvider)?.userId);
