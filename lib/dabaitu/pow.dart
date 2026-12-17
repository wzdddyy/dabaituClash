import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show compute;

int _fnv1a(String text) {
  var hash = 2166136261;
  for (final unit in text.codeUnits) {
    hash ^= unit;
    hash =
        (hash +
            ((hash << 1) +
                (hash << 4) +
                (hash << 7) +
                (hash << 8) +
                (hash << 24))) &
        0xFFFFFFFF;
  }
  return hash;
}

String _prng(String seed, int length) {
  var state = _fnv1a(seed);
  final buffer = StringBuffer();
  var total = 0;
  while (total < length) {
    state = (state ^ ((state << 13) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    state = (state ^ (state >> 17)) & 0xFFFFFFFF;
    state = (state ^ ((state << 5) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    buffer.write(state.toRadixString(16).padLeft(8, '0'));
    total += 8;
  }
  return buffer.toString().substring(0, length);
}

String _sha256Hex(String text) => sha256.convert(utf8.encode(text)).toString();

List<int> solveChallenge(Map<String, dynamic> payload) {
  final challenge =
      (payload['challenge'] as Map?)?.cast<String, dynamic>() ?? {};
  final token = payload['token'] as String? ?? '';
  final count = (challenge['c'] as num?)?.toInt() ?? 0;
  final size = (challenge['s'] as num?)?.toInt() ?? 0;
  final difficulty = (challenge['d'] as num?)?.toInt() ?? 0;
  final solutions = <int>[];
  for (var index = 1; index <= count; index++) {
    final salt = _prng('$token$index', size);
    final target = _prng('${token}${index}d', difficulty);
    var nonce = 0;
    while (true) {
      if (_sha256Hex('$salt$nonce').startsWith(target)) {
        solutions.add(nonce);
        break;
      }
      nonce++;
    }
  }
  return solutions;
}

Future<List<int>> solveChallengeAsync(Map<String, dynamic> payload) =>
    compute(solveChallenge, payload);
