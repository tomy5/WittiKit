#pragma once
#import <Cocoa/Cocoa.h>

typedef NS_ENUM(NSInteger, Tile) {
    NoTile = -1, LeftHalf, RightHalf, TopHalf, BottomHalf,
    TopLeft, TopRight, BottomLeft, BottomRight, FillScreen, Restore, TileCount
};

// Cocoa coordinates: y grows upward. Give any odd point to the right/top.
static inline NSRect tileFrame(NSRect r, Tile tile) {
    CGFloat x = floor(r.size.width/2), y = floor(r.size.height/2);
    if (tile==LeftHalf || tile==TopLeft || tile==BottomLeft) r.size.width=x;
    if (tile==RightHalf || tile==TopRight || tile==BottomRight) {
        r.origin.x+=x;
        r.size.width-=x;
    }
    if (tile==BottomHalf || tile==BottomLeft || tile==BottomRight) r.size.height=y;
    if (tile==TopHalf || tile==TopLeft || tile==TopRight) {
        r.origin.y+=y;
        r.size.height-=y;
    }
    return r;
}

// AX coordinates: y grows downward from the top of the primary display.
static inline NSRect flipRect(NSRect r, CGFloat primaryHeight) {
    r.origin.y = primaryHeight - NSMaxY(r);
    return r;
}

static inline Tile edgeTile(NSRect screen, NSPoint point) {
    CGFloat x = point.x - NSMinX(screen), y = point.y - NSMinY(screen);
    CGFloat dx = MIN(x,screen.size.width-x), dy = MIN(y,screen.size.height-y);
    if (dx < 0 || dy < 0 || MIN(dx,dy)>14) return NoTile;
    BOOL left = point.x < NSMidX(screen), top = point.y > NSMidY(screen);
    if (MAX(dx,dy)<=78) return top ? (left ? TopLeft : TopRight) : (left ? BottomLeft : BottomRight);
    return dx<dy ? (left ? LeftHalf : RightHalf) : (top ? TopHalf : BottomHalf);
}

// Prefer a display directly along the requested axis over a diagonal one.
static inline CGFloat directionCost(NSRect from, NSRect to, Tile direction) {
    CGFloat x = NSMidX(to)-NSMidX(from), y = NSMidY(to)-NSMidY(from);
    BOOL horizontal = direction==LeftHalf || direction==RightHalf;
    CGFloat along = horizontal ? x : y;
    if (direction==LeftHalf || direction==BottomHalf) along = -along;
    CGFloat across = fabs(horizontal ? y : x);
    if (along<=0 || across>along) return CGFLOAT_MAX;
    return along + across;
}

// An edge shortcut crosses displays only if the window already touches that
// edge. Full-width windows must still be able to snap locally in either direction.
static inline Tile crossingTile(NSRect window, NSRect area, Tile direction) {
    if (direction!=LeftHalf && direction!=RightHalf) return NoTile;
    BOOL left=direction==LeftHalf;
    CGFloat gap=left ? NSMinX(window)-NSMinX(area) : NSMaxX(area)-NSMaxX(window);
    if (fabs(gap)>2 || NSWidth(window)>=NSWidth(area)-2) return NoTile;
    if (fabs(NSHeight(window)-NSHeight(area)/2)<=2) {
        if (fabs(NSMaxY(window)-NSMaxY(area))<=2) return left ? TopRight : TopLeft;
        if (fabs(NSMinY(window)-NSMinY(area))<=2) return left ? BottomRight : BottomLeft;
    }
    return left ? RightHalf : LeftHalf;
}

static inline NSRect transferFrame(NSRect r, NSRect from, NSRect to) {
    for (Tile t=LeftHalf; t<=FillScreen; ++t) {
        NSRect f=tileFrame(from,t);
        if (fabs(NSMinX(f)-NSMinX(r))<=1 && fabs(NSMinY(f)-NSMinY(r))<=1 &&
            fabs(NSMaxX(f)-NSMaxX(r))<=1 && fabs(NSMaxY(f)-NSMaxY(r))<=1)
            return tileFrame(to,t);
    }
    // Preserve a free window's point size and its relative position in the spare space.
    CGFloat dx=NSWidth(from)-NSWidth(r), dy=NSHeight(from)-NSHeight(r);
    CGFloat x=dx>0 ? (NSMinX(r)-NSMinX(from))/dx : .5;
    CGFloat y=dy>0 ? (NSMinY(r)-NSMinY(from))/dy : .5;
    CGFloat w=MIN(NSWidth(r),NSWidth(to)), h=MIN(NSHeight(r),NSHeight(to));
    return NSMakeRect(NSMinX(to)+round(MAX(0,MIN(1,x))*(NSWidth(to)-w)),
                      NSMinY(to)+round(MAX(0,MIN(1,y))*(NSHeight(to)-h)),w,h);
}

// AX positions refer to the top-left corner. Shrink before moving to a
// smaller display, but move first when the new size needs more space.
typedef NS_OPTIONS(NSUInteger, PlacementStep) { PlacementDone, MoveOnly, ResizeOnly };
static inline PlacementStep placementStep(NSRect current, NSRect goal, PlacementStep applied) {
    BOOL move = fabs(NSMinX(current)-NSMinX(goal))>1 || fabs(NSMaxY(current)-NSMaxY(goal))>1;
    BOOL resize = fabs(NSWidth(current)-NSWidth(goal))>1 || fabs(NSHeight(current)-NSHeight(goal))>1;
    // Chrome may constrain the top edge to the menu bar. Don't repeat
    // that move at the expense of the remaining resize.
    if (applied & MoveOnly) move=NO;
    if (applied & ResizeOnly) resize=NO;
    if (!resize) return move ? MoveOnly : PlacementDone;
    if (!move || (NSWidth(goal)<=NSWidth(current) && NSHeight(goal)<=NSHeight(current)))
        return ResizeOnly;
    return MoveOnly;
}
