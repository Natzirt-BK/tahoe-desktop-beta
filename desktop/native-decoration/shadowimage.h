// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include <QImage>
#include <algorithm>
#include <cmath>

inline QImage tahoeShadowImage(double opacity)
{
    constexpr int padding=40, radius=24, body=radius*2+1, extent=body+2*padding;
    constexpr double centre=padding+body/2.0, half=body/2.0;
    QImage image(extent,extent,QImage::Format_ARGB32_Premultiplied);
    image.fill(Qt::transparent);
    auto distance=[](double x,double y) {
        const double qx=std::abs(x-centre)-(half-radius);
        const double qy=std::abs(y-centre)-(half-radius);
        return std::hypot(std::max(qx,0.0),std::max(qy,0.0))+std::min(std::max(qx,qy),0.0)-radius;
    };
    for(int y=0;y<extent;y++)for(int x=0;x<extent;x++) {
        const double outside=std::clamp(distance(x+.5,y+.5)+.5,0.0,1.0);
        const double alpha=opacity*.5*std::erfc(distance(x+.5,y+.5-5)/(std::sqrt(2.0)*10))*outside;
        image.setPixel(x,y,qRgba(0,0,0,std::clamp(int(std::round(alpha*255)),0,255)));
    }
    return image;
}
