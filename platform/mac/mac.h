#pragma once
#import <Foundation/Foundation.h>
#include "kr.h"

typedef struct {
    uint64_t flag;
    uint64_t timeout_ns;
    int64_t modifier;
    uint16_t target;
} KRMacTap;

@interface KRProfile : NSObject
@property (nonatomic, readonly) NSArray<NSDictionary *> *mappings;
@property (nonatomic, readonly) BOOL hasTaps;
- (const KRMacTap *)tapForKey:(int64_t)code;
@end

KRProfile *kr_load(BOOL create);
void kr_configure(void);
void kr_error(NSString *message);
