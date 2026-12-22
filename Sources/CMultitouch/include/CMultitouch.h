#ifndef CMULTITOUCH_H
#define CMULTITOUCH_H

#include <stdint.h>

// Layout of the contact records delivered by the private MultitouchSupport
// framework. Undocumented by Apple; the framework itself is loaded at runtime.

typedef struct { float x, y; } BPVector;
typedef struct { BPVector position, velocity; } BPReadout;

typedef struct {
    int32_t frame;
    double timestamp;
    int32_t identifier;
    int32_t state;          // 4 = touching down, 5 = touching
    int32_t fingerID;
    int32_t handID;
    BPReadout normalized;   // 0...1, origin bottom left
    float size;
    int32_t reserved1;
    float angle;
    float majorAxis;        // millimetres
    float minorAxis;        // millimetres
    BPReadout absolute;
    int32_t reserved2;
    int32_t reserved3;
    float density;
} BPContact;

_Static_assert(sizeof(BPContact) == 96, "Unexpected contact record size");

typedef void *BPDeviceRef;
typedef void (*BPFrameCallback)(BPDeviceRef device, const BPContact *contacts,
                                int32_t count, double timestamp, int32_t frame);

#endif
