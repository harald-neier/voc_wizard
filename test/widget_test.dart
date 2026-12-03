import 'package:flutter_test/flutter_test.dart';
import '../lib/main.dart';
void main() {
  test('App role and title agree', () {
    expect(['parent', 'child'], contains(appRole));
    expect(appTitle, isParent ? 'Voc Wizard Parent' : 'Voc Wizard');
  });
}
