#include "shadowimage.h"
#include <iostream>
int main(){
 auto im=tahoeShadowImage(.35);
 const int p=40,r=24;
 if(qAlpha(im.pixel(p+r,p+r))!=0)return 1; // window interior stays transparent
 if(qAlpha(im.pixel(p,p))==0)return 2; // rounded cutout carries only a soft shadow
 if(qRed(im.pixel(p,p))!=0||qGreen(im.pixel(p,p))!=0||qBlue(im.pixel(p,p))!=0)return 3;
 if(qAlpha(im.pixel(p+r,p-10))==0)return 4;
 if(qAlpha(im.pixel(0,0))>1)return 5;
 if(qAlpha(tahoeShadowImage(.18).pixel(p,p))>=qAlpha(im.pixel(p,p)))return 6;
 std::cout<<"Rounded shadow: transparent interior, black-only exterior, smooth falloff verified\n";
}
