#ifndef SIDECAR_PIVOT_CG_VIRTUAL_DISPLAY_PRIVATE_H_
#define SIDECAR_PIVOT_CG_VIRTUAL_DISPLAY_PRIVATE_H_

// CoreGraphics의 비공개 가상 디스플레이 클래스 선언.
// SDK 헤더에 선언이 없어서 직접 선언한다. 심볼은 CoreGraphics 프레임워크에 있다.
// 시그니처는 macOS 27.2.1 런타임에서 읽은 값이다.

#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/**
 * @brief 가상 디스플레이가 제공하는 화면 모드 하나
 */
@interface CGVirtualDisplayMode : NSObject

/** @brief 모드의 가로 크기. hiDPI가 1이면 포인트 단위다. */
@property(readonly, nonatomic) unsigned int width;
/** @brief 모드의 세로 크기. hiDPI가 1이면 포인트 단위다. */
@property(readonly, nonatomic) unsigned int height;
/** @brief 주사율(Hz) */
@property(readonly, nonatomic) double refreshRate;

/**
 * @brief 화면 모드를 만든다
 * @param width 가로 크기
 * @param height 세로 크기
 * @param refreshRate 주사율(Hz)
 * @return 화면 모드
 */
- (instancetype)initWithWidth:(unsigned int)width
                       height:(unsigned int)height
                  refreshRate:(double)refreshRate;

@end

/**
 * @brief 가상 디스플레이에 적용하는 설정
 */
@interface CGVirtualDisplaySettings : NSObject

/** @brief 1이면 모드 크기를 포인트로 해석하고 2배 픽셀 버퍼를 만든다. */
@property(nonatomic) unsigned int hiDPI;
/** @brief 제공할 화면 모드 목록 */
@property(retain, nonatomic) NSArray<CGVirtualDisplayMode *> *modes;

@end

/**
 * @brief 가상 디스플레이를 만들 때 넘기는 하드웨어 정보
 */
@interface CGVirtualDisplayDescriptor : NSObject

/** @brief 시스템이 콜백을 부르는 큐 */
@property(retain, nonatomic) dispatch_queue_t queue;
/** @brief 시스템 설정에 보이는 화면 이름 */
@property(retain, nonatomic) NSString *name;
/** @brief 제조사 번호 */
@property(nonatomic) unsigned int vendorID;
/** @brief 제품 번호 */
@property(nonatomic) unsigned int productID;
/** @brief 일련번호 */
@property(nonatomic) unsigned int serialNum;
/** @brief 지원하는 최대 가로 픽셀 수 */
@property(nonatomic) unsigned int maxPixelsWide;
/** @brief 지원하는 최대 세로 픽셀 수 */
@property(nonatomic) unsigned int maxPixelsHigh;
/** @brief 화면의 물리 크기(mm) */
@property(nonatomic) CGSize sizeInMillimeters;

@end

/**
 * @brief 가상 디스플레이. 객체가 해제되면 화면도 사라진다.
 */
@interface CGVirtualDisplay : NSObject

/** @brief 시스템이 부여한 디스플레이 ID */
@property(readonly, nonatomic) CGDirectDisplayID displayID;

/**
 * @brief 가상 디스플레이를 만든다
 * @param descriptor 하드웨어 정보
 * @return 가상 디스플레이. 실패하면 nil
 */
- (nullable instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;

/**
 * @brief 화면 모드 설정을 적용한다
 * @param settings 적용할 설정
 * @return 성공하면 YES
 */
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;

@end

NS_ASSUME_NONNULL_END

#endif  // SIDECAR_PIVOT_CG_VIRTUAL_DISPLAY_PRIVATE_H_
