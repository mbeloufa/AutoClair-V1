import 'package:autoclair_app/features/premium/premium_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const keys=['sales_enabled','billing_ingest_enabled','billing_qa_approved','document_credits_enabled','vehicle360_credits_enabled','other_credits_enabled'];
  final all={for(final key in keys)key:true};
  bool allowed(Object? flags,{bool web=false,TargetPlatform platform=TargetPlatform.android}) =>
    commercialCheckoutAllowed(flags,isWeb:web,platform:platform);
  test('Android checkout requires every true server flag, not just sales',(){
    expect(allowed(all),isTrue);
    for(final key in keys){
      expect(allowed({...all,key:false}),isFalse,reason:key);
      expect(allowed({...all}..remove(key)),isFalse,reason:key);
    }
    expect(allowed(null),isFalse);
    expect(allowed({...all,'sales_enabled':'true'}),isFalse);
  });
  test('Android-only ledger cannot be used for iOS or web checkout',(){
    expect(allowed(all,platform:TargetPlatform.iOS),isFalse);
    expect(allowed(all,web:true),isFalse);
    expect(allowed(all,platform:TargetPlatform.windows),isFalse);
  });
}
