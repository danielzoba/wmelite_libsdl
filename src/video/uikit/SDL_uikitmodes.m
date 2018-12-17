/*
  Simple DirectMedia Layer
  Copyright (C) 1997-2016 Sam Lantinga <slouken@libsdl.org>

  This software is provided 'as-is', without any express or implied
  warranty.  In no event will the authors be held liable for any damages
  arising from the use of this software.

  Permission is granted to anyone to use this software for any purpose,
  including commercial applications, and to alter it and redistribute it
  freely, subject to the following restrictions:

  1. The origin of this software must not be misrepresented; you must not
     claim that you wrote the original software. If you use this software
     in a product, an acknowledgment in the product documentation would be
     appreciated but is not required.
  2. Altered source versions must be plainly marked as such, and must not be
     misrepresented as being the original software.
  3. This notice may not be removed or altered from any source distribution.
*/
#include "../../SDL_internal.h"

#if SDL_VIDEO_DRIVER_UIKIT

#include "SDL_assert.h"
#include "SDL_uikitmodes.h"

#include "SDL_log.h"

#include <sys/utsname.h>

@implementation SDL_DisplayData

@synthesize uiscreen;

@end

@implementation SDL_DisplayModeData

@synthesize uiscreenmode;

@end


static int
UIKit_AllocateDisplayModeData(SDL_DisplayMode * mode,
    UIScreenMode * uiscreenmode)
{
    SDL_DisplayModeData *data = nil;

    if (uiscreenmode != nil) {
        /* Allocate the display mode data */
        data = [[SDL_DisplayModeData alloc] init];
        if (!data) {
            return SDL_OutOfMemory();
        }

        data.uiscreenmode = uiscreenmode;
    }

    mode->driverdata = (void *) CFBridgingRetain(data);

    return 0;
}

static void
UIKit_FreeDisplayModeData(SDL_DisplayMode * mode)
{
    if (mode->driverdata != NULL) {
        CFRelease(mode->driverdata);
        mode->driverdata = NULL;
    }
}

static int
UIKit_AddSingleDisplayMode(SDL_VideoDisplay * display, int w, int h,
    UIScreenMode * uiscreenmode)
{
    SDL_DisplayMode mode;
    SDL_zero(mode);

    mode.format = SDL_PIXELFORMAT_ABGR8888;
    mode.refresh_rate = 0;
    if (UIKit_AllocateDisplayModeData(&mode, uiscreenmode) < 0) {
        return -1;
    }

    mode.w = w;
    mode.h = h;
    if (SDL_AddDisplayMode(display, &mode)) {
        return 0;
    } else {
        UIKit_FreeDisplayModeData(&mode);
        return -1;
    }
}

static int
UIKit_AddDisplayMode(SDL_VideoDisplay * display, int w, int h,
                     UIScreenMode * uiscreenmode, SDL_bool addRotation)
{
    if (UIKit_AddSingleDisplayMode(display, w, h, uiscreenmode) < 0) {
        return -1;
    }

    if (addRotation) {
        /* Add the rotated version */
        if (UIKit_AddSingleDisplayMode(display, h, w, uiscreenmode) < 0) {
            return -1;
        }
    }

    return 0;
}

static int
UIKit_AddDisplay(UIScreen *uiscreen)
{
    CGSize size = uiscreen.bounds.size;

    /* Make sure the width/height are oriented correctly */
    if (UIKit_IsDisplayLandscape(uiscreen) != (size.width > size.height)) {
        CGFloat height = size.width;
        size.width = size.height;
        size.height = height;
    }

    SDL_VideoDisplay display;
    SDL_DisplayMode mode;
    SDL_zero(mode);
    mode.format = SDL_PIXELFORMAT_ABGR8888;
    mode.w = (int) size.width;
    mode.h = (int) size.height;

    UIScreenMode *uiscreenmode = uiscreen.currentMode;

    if (UIKit_AllocateDisplayModeData(&mode, uiscreenmode) < 0) {
        return -1;
    }

    SDL_zero(display);
    display.desktop_mode = mode;
    display.current_mode = mode;

    /* Allocate the display data */
    SDL_DisplayData *data = [[SDL_DisplayData alloc] init];
    if (!data) {
        UIKit_FreeDisplayModeData(&display.desktop_mode);
        return SDL_OutOfMemory();
    }

    data.uiscreen = uiscreen;

    display.driverdata = (void *) CFBridgingRetain(data);
    SDL_AddVideoDisplay(&display);

    return 0;
}

SDL_bool
UIKit_IsDisplayLandscape(UIScreen *uiscreen)
{
#if !TARGET_OS_TV
    if (uiscreen == [UIScreen mainScreen]) {
        return UIInterfaceOrientationIsLandscape([UIApplication sharedApplication].statusBarOrientation);
    } else
#endif /* !TARGET_OS_TV */
    {
        CGSize size = uiscreen.bounds.size;
        return (size.width > size.height);
    }
}

int
UIKit_InitModes(_THIS)
{
    @autoreleasepool {
        for (UIScreen *uiscreen in [UIScreen screens]) {
            if (UIKit_AddDisplay(uiscreen) < 0) {
                return -1;
            }
        }
    }

    return 0;
}

void
UIKit_GetDisplayModes(_THIS, SDL_VideoDisplay * display)
{
    @autoreleasepool {
        SDL_DisplayData *data = (__bridge SDL_DisplayData *) display->driverdata;

        SDL_bool isLandscape = UIKit_IsDisplayLandscape(data.uiscreen);
        SDL_bool addRotation = (data.uiscreen == [UIScreen mainScreen]);
        CGFloat scale = data.uiscreen.scale;
        NSArray *availableModes = nil;

#if TARGET_OS_TV
        addRotation = SDL_FALSE;
        availableModes = @[data.uiscreen.currentMode];
#else
        availableModes = data.uiscreen.availableModes;
#endif

// #ifdef __IPHONE_8_0

// Disable this here because it reports incorrect modes (too big screen).
// It is ok for opengles where it assures that the render size is equal to
// the display resolution to avoid another scaling step, but not here.
#if 0
        /* The UIScreenMode of an iPhone 6 Plus should be 1080x1920 rather than
         * 1242x2208 (414x736@3x), so we should use the native scale. */
        if ([data.uiscreen respondsToSelector:@selector(nativeScale)]) {
            scale = data.uiscreen.nativeScale;

#ifdef DEBUG_OVERRIDE_SIMULATOR_SCALE_VALUES            
            scale = 2.608;
            SDL_Log("overwrite native scale: %f", (float) scale);
#endif
 
        }
#endif

        for (UIScreenMode *uimode in availableModes) {
            /* The size of a UIScreenMode is in pixels, but we deal exclusively
             * in points (except in SDL_GL_GetDrawableSize.) */
             
            int w = (int)(uimode.size.width / scale);
            int h = (int)(uimode.size.height / scale);

#ifdef DEBUG_OVERRIDE_SIMULATOR_RESOLUTION_VALUES            
			w = 1920;
			h = 1080;
             
            SDL_Log("Overwritten screen size in pixels: w=%d h=%d.", w, h);

			w = w / scale;
			h = h / scale;
			
			SDL_Log("Overwritten screen size in points: w=%d h=%d.", w, h);
#endif

            /* Make sure the width/height are oriented correctly */
            if (isLandscape != (w > h)) {
                int tmp = w;
                w = h;
                h = tmp;
            }

            UIKit_AddDisplayMode(display, w, h, uimode, addRotation);
        }
    }
}

int
UIKit_SetDisplayMode(_THIS, SDL_VideoDisplay * display, SDL_DisplayMode * mode)
{
    @autoreleasepool {
        SDL_DisplayData *data = (__bridge SDL_DisplayData *) display->driverdata;

#if !TARGET_OS_TV
        SDL_DisplayModeData *modedata = (__bridge SDL_DisplayModeData *)mode->driverdata;
        [data.uiscreen setCurrentMode:modedata.uiscreenmode];
#endif

        if (data.uiscreen == [UIScreen mainScreen]) {
            /* [UIApplication setStatusBarOrientation:] no longer works reliably
             * in recent iOS versions, so we can't rotate the screen when setting
             * the display mode. */
            if (mode->w > mode->h) {
                if (!UIKit_IsDisplayLandscape(data.uiscreen)) {
                    return SDL_SetError("Screen orientation does not match display mode size");
                }
            } else if (mode->w < mode->h) {
                if (UIKit_IsDisplayLandscape(data.uiscreen)) {
                    return SDL_SetError("Screen orientation does not match display mode size");
                }
            }
        }
    }

    return 0;
}

int
UIKit_GetDisplayUsableBounds(_THIS, SDL_VideoDisplay * display, SDL_Rect * rect)
{
    @autoreleasepool {
        int displayIndex = (int) (display - _this->displays);
        SDL_DisplayData *data = (__bridge SDL_DisplayData *) display->driverdata;

        /* the default function iterates displays to make a fake offset,
         as if all the displays were side-by-side, which is fine for iOS. */
        if (SDL_GetDisplayBounds(displayIndex, rect) < 0) {
            return -1;
        }

        CGRect frame = data.uiscreen.bounds;

#if !TARGET_OS_TV
        if (!UIKit_IsSystemVersionAtLeast(7.0)) {
            frame = [data.uiscreen applicationFrame];
        }
#endif

        rect->x += frame.origin.x;
        rect->y += frame.origin.y;
        rect->w = frame.size.width;
        rect->h = frame.size.height;
    }

    return 0;
}

void
UIKit_QuitModes(_THIS)
{
    /* Release Objective-C objects, so higher level doesn't free() them. */
    int i, j;
    @autoreleasepool {
        for (i = 0; i < _this->num_displays; i++) {
            SDL_VideoDisplay *display = &_this->displays[i];

            UIKit_FreeDisplayModeData(&display->desktop_mode);
            for (j = 0; j < display->num_display_modes; j++) {
                SDL_DisplayMode *mode = &display->display_modes[j];
                UIKit_FreeDisplayModeData(mode);
            }

            if (display->driverdata != NULL) {
                CFRelease(display->driverdata);
                display->driverdata = NULL;
            }
        }
    }
}

// good overview here: https://www.paintcodeapp.com/news/ultimate-guide-to-iphone-resolutions
//
// as of 2017, these are the different DPI values of ios devices:
//
// default iphone and ipod:                       163 dpi (* scale factor 1..2)
// big iphones (6 plus, 6s plus, 7 plus, 8 plus): 133 dpi (* scale factor 3)
// iphone X:                                      153 dpi (* scale factor 3)
// default ipad (incl. ipad pro):                 132 dpi (* scale factor 1..2)
// ipad mini:                                     163 dpi (* scale factor 1..2)

NSString *machineName()
{
    struct utsname systemInfo;
    if (uname(&systemInfo) < 0) {
        return nil;
    } else {
        return [NSString stringWithCString:systemInfo.machine
                              encoding:NSUTF8StringEncoding];
    }
}

// detects iPad mini by machine id
BOOL isIpadMini()
{

    NSString *machName = machineName();
    if (machName == nil) return NO;

    BOOL isMini = NO;
    if (    [machName isEqualToString:@"iPad2,5"]    // ipad mini variants
         || [machName isEqualToString:@"iPad2,6"]
         || [machName isEqualToString:@"iPad2,7"]
         || [machName isEqualToString:@"iPad4,4"]    // ipad mini retina variants
         || [machName isEqualToString:@"iPad4,5"]
         || [machName isEqualToString:@"iPad4,6"]
         || [machName isEqualToString:@"iPad4,7"]    // ipad mini 3 variants
         || [machName isEqualToString:@"iPad4,8"]
         || [machName isEqualToString:@"iPad4,9"]
         || [machName isEqualToString:@"iPad5,1"]    // ipad mini 4 variants
         || [machName isEqualToString:@"iPad5,2"])
    {
        isMini = YES;
    }
    return isMini;
}

// detects iPhone 6 plus, iPhone 6s plus, iphone 7 plus and iphone 8 plus
BOOL isIPhone6Plus()
{

    NSString *machName = machineName();
    if (machName == nil) return NO;

    BOOL isIPhone6Plus = NO;
    if (    [machName isEqualToString:@"iPhone7,1"]    // iphone 6 plus
         || [machName isEqualToString:@"iPhone8,2"]    // iphone 6s plus
         || [machName isEqualToString:@"iPhone9,2"]    // iphone 7 plus
         || [machName isEqualToString:@"iPhone9,4"]    // iphone 7 plus
         || [machName isEqualToString:@"iPhone10,2"]    // iphone 8 plus
         || [machName isEqualToString:@"iPhone10,5"])   // iphone 8 plus
    {
        isIPhone6Plus = YES;
    }
    return isIPhone6Plus;
}

// detects iPhone X
BOOL isIPhoneX()
{

    NSString *machName = machineName();
    if (machName == nil) return NO;

    BOOL isIPhoneX = NO;
    if (    [machName isEqualToString:@"iPhone10,3"]    // iphone X
         || [machName isEqualToString:@"iPhone10,6"]    // iphone X
         || [machName isEqualToString:@"iPhone11,2"]    // iphone XS
         || [machName isEqualToString:@"iPhone11,4"]    // iphone XS Max
         || [machName isEqualToString:@"iPhone11,6"])   // iphone XS Max  
    {
    	// note that iphone XR is excluded (covered by standard dpi value)
        isIPhoneX = YES;
    }
    return isIPhoneX;
}

int 
UIKit_GetDisplayDPI(_THIS, SDL_VideoDisplay * display, float * ddpi, float * hdpi, float * vdpi)
{
	float scale = 1;
	
	// although for the iphones 6/7/8 plus the "nativeScale" property would be correct,
	// the hard-coded values are chosen such that the "normal" scale is still correct
	// and delivers the proper DPI values
	
	if ([[UIScreen mainScreen] respondsToSelector:@selector(scale)]) {
		scale = [[UIScreen mainScreen] scale];
		
		// up to now, supported phones will report "2.0" or "3.0" ("plus" models and "X")
		// and tablets will always return "2.0"
		
		// "1.0" was only valid before the "high resolution display" era 
	}
	
	float dpi;
	if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPad) {
		// all "normal" ipads have 264 dpi
		dpi = 132;
	} else if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
		// all older and smaller iphones have 326 dpi
		dpi = 163;
	} else {
		// could be unknown, apple tv, carplay, ... ???
		dpi = 160;
	}
	
	// exceptions
	
	if (isIpadMini() == YES)
	{
		// mini ipads have 326 dpi
		dpi = 163;
	}
	
	if (isIPhone6Plus() == YES)
	{
		// "plus" phones have 401 dpi
		dpi = 133;
	}
	
	if (isIPhoneX() == YES)
	{
		// most of the X phones have 458 dpi 
		dpi = 153;
	}
	
	*ddpi = scale;
	*hdpi = dpi;
	*vdpi = dpi;
	
	return 0;
}

#endif /* SDL_VIDEO_DRIVER_UIKIT */

/* vi: set ts=4 sw=4 expandtab: */
