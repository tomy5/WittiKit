#import "../src/windows/Layout.h"
#include <assert.h>
int main(void) {
    NSRect screen = NSMakeRect(-1920,956,1920,1080);
    NSRect area = NSMakeRect(-1920,981,1919,1021);
    for (Tile t=LeftHalf;t<=BottomRight;t++) {
        NSRect f=tileFrame(area,t);
        assert(NSContainsRect(area,f));
        assert(NSEqualRects(f,flipRect(flipRect(f,956),956)));
        NSPoint edge = NSMakePoint(NSMinX(f)==NSMinX(area)?NSMinX(screen):NSMaxX(screen),
                                   NSMinY(f)==NSMinY(area)?NSMinY(screen):NSMaxY(screen));
        if (t<=RightHalf) edge.y=NSMidY(screen);
        if (t==TopHalf || t==BottomHalf) edge.x=NSMidX(screen);
        assert(edgeTile(screen,edge)==t);
    }
    assert(edgeTile(screen,NSMakePoint(-960,1500))==NoTile);
    for (int i=0;i<4;i++) {
        Tile pairs[][3]={{LeftHalf,RightHalf,FillScreen},{TopHalf,BottomHalf,FillScreen},
                         {TopLeft,BottomLeft,LeftHalf},{TopRight,BottomRight,RightHalf}};
        NSRect a=tileFrame(area,pairs[i][0]),b=tileFrame(area,pairs[i][1]);
        assert(!NSIntersectsRect(a,b));
        assert(NSEqualRects(NSUnionRect(a,b),tileFrame(area,pairs[i][2])));
    }
    NSRect laptop=NSMakeRect(0,66,1470,857), dell=NSMakeRect(-571,956,2560,1440);
    assert(directionCost(laptop,dell,TopHalf)<CGFLOAT_MAX);
    assert(directionCost(dell,laptop,BottomHalf)<CGFLOAT_MAX);
    assert(directionCost(laptop,dell,LeftHalf)==CGFLOAT_MAX);
    assert(directionCost(laptop,dell,BottomHalf)==CGFLOAT_MAX);
    assert(directionCost(laptop,NSOffsetRect(laptop,1470,0),RightHalf)<CGFLOAT_MAX);
    assert(directionCost(laptop,NSOffsetRect(laptop,-1470,0),LeftHalf)<CGFLOAT_MAX);
    for (Tile t=LeftHalf;t<=FillScreen;t++) {
        NSRect a=tileFrame(laptop,t), b=tileFrame(dell,t);
        assert(NSEqualRects(transferFrame(a,laptop,dell),b));
        assert(NSEqualRects(transferFrame(b,dell,laptop),a));
    }
    NSRect freeWindow=NSMakeRect(0,66,500,400);
    assert(NSEqualRects(transferFrame(freeWindow,laptop,dell),NSMakeRect(-571,956,500,400)));
    assert(NSContainsRect(laptop,transferFrame(NSMakeRect(-800,900,1700,1100),dell,laptop)));
    assert(crossingTile(laptop,laptop,RightHalf)==NoTile);
    assert(crossingTile(tileFrame(laptop,LeftHalf),laptop,LeftHalf)==RightHalf);
    assert(crossingTile(tileFrame(dell,RightHalf),dell,RightHalf)==LeftHalf);
    assert(crossingTile(tileFrame(dell,RightHalf),dell,LeftHalf)==NoTile);
    assert(crossingTile(tileFrame(laptop,TopRight),laptop,RightHalf)==TopLeft);
    assert(crossingTile(tileFrame(laptop,BottomLeft),laptop,LeftHalf)==BottomRight);
    assert(crossingTile(tileFrame(laptop,LeftHalf),laptop,TopHalf)==NoTile);
    assert(crossingTile(NSInsetRect(laptop,20,20),laptop,LeftHalf)==NoTile);
    NSRect small=tileFrame(laptop,LeftHalf), large=tileFrame(dell,RightHalf);
    assert(placementStep(small,large,0)==MoveOnly);
    assert(placementStep(large,small,0)==ResizeOnly);
    assert(placementStep(small,tileFrame(laptop,RightHalf),0)==MoveOnly);
    assert(placementStep(laptop,small,0)==ResizeOnly);
    assert(placementStep(large,large,0)==PlacementDone);
    assert(placementStep(NSOffsetRect(large,0,1),large,0)==PlacementDone);
    NSRect constrained=NSMakeRect(NSMinX(large),NSMaxY(large)-31-NSHeight(small),NSWidth(small),NSHeight(small));
    assert(placementStep(constrained,large,MoveOnly)==ResizeOnly);
    assert(placementStep(constrained,small,ResizeOnly)==MoveOnly);
    assert(placementStep(constrained,large,MoveOnly|ResizeOnly)==PlacementDone);
    puts("Layout tests passed");
}
