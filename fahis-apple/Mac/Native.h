#import <Foundation/Foundation.h>
#import "Burn.h"
NS_ASSUME_NONNULL_BEGIN
/// حساسات الحرارة في معالجات أبل: [{n,v}]
NSArray<NSDictionary *> *FHHidTemps(void);
/// أسماء مفاتيح الحرارة المتوفرة في متحكم النظام
NSArray<NSString *> *FHSmcTempKeys(void);
NSNumber *_Nullable FHSmc(NSString *key);
/// سجل صحة القرص الداخلي
NSDictionary *_Nullable FHNvme(void);
/// ميزة تكيّف ألوان الشاشة: {supported,available}
NSDictionary *_Nullable FHTrueTone(void);
NS_ASSUME_NONNULL_END
