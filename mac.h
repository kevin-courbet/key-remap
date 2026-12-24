#pragma once
#import <Foundation/Foundation.h>

typedef struct {
    uint64_t flag;
    uint64_t timeout_ns;
    int64_t modifier;
    uint16_t target;
} KRTap;

@interface KRProfile : NSObject
@property (nonatomic, readonly) NSArray<NSDictionary *> *mappings;
@property (nonatomic, readonly) BOOL hasTaps;
- (const KRTap *)tapForKey:(int64_t)code;
@end

KRProfile *kr_load(BOOL create);
void kr_configure(void);
void kr_start(void);
void kr_stop(void);
void kr_reload(void);
void kr_error(NSString *message);
