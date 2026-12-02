import 'package:flutter_test/flutter_test.dart';
import 'package:shavix/core/match.dart';

void main() {
  test('normalize and score', () {
    expect(TextMatch.normalize("I'm OK!"), 'i am okay');
    expect(TextMatch.alignScore('I agree with you', 'i agree with you'), 1.0);
  });
}
