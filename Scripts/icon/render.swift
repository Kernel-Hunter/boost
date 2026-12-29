import Metal; import Foundation; import ImageIO; import CoreGraphics; import UniformTypeIdentifiers
let a=CommandLine.arguments, scene=Int32(a[1])!, size=Int(a[2])!, passes=Int32(a[3])!, out=a[4]
struct U { var scene:Int32,size:Int32,pass:Int32,spp:Int32 }
let dev=MTLCreateSystemDefaultDevice()!, q=dev.makeCommandQueue()!
let lib=try dev.makeLibrary(source:String(contentsOfFile:"shader.metal",encoding:.utf8),options:nil)
let pipe=try dev.makeComputePipelineState(function:lib.makeFunction(name:"draw")!)
let buf=dev.makeBuffer(length:size*size*16,options:.storageModeShared)!
for p in 0..<passes { var u=U(scene:scene,size:Int32(size),pass:p,spp:4); let c=q.makeCommandBuffer()!,e=c.makeComputeCommandEncoder()!
 e.setComputePipelineState(pipe);e.setBuffer(buf,offset:0,index:0);e.setBytes(&u,length:16,index:1);e.dispatchThreads(MTLSize(width:size,height:size,depth:1),threadsPerThreadgroup:MTLSize(width:16,height:16,depth:1));e.endEncoding();c.commit();c.waitUntilCompleted(); if let x=c.error {print(x);exit(1)} }
let f=buf.contents().bindMemory(to:SIMD4<Float>.self,capacity:size*size); var px=[UInt8](repeating:255,count:size*size*4)
for i in 0..<size*size { let v=f[i]/max(f[i].w,1), cover=f[i].w/Float(passes*4); let l=0.2126*v[0]+0.7152*v[1]+0.0722*v[2]; for k in 0..<3 { var x=max(0,l+(v[k]-l)*1.12); x=x<0.6 ? x : 0.6+0.4*(1-exp(-(x-0.6)/0.4)); let g=x<=0.0031308 ? 12.92*x : 1.055*pow(x,1/2.4)-0.055; px[i*4+k]=UInt8(max(0,min(255,g*255*cover))) }; px[i*4+3]=UInt8(min(255,cover*255)) }
let ctx=CGContext(data:&px,width:size,height:size,bitsPerComponent:8,bytesPerRow:size*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
let d=CGImageDestinationCreateWithURL(URL(fileURLWithPath:out) as CFURL,UTType.png.identifier as CFString,1,nil)!; CGImageDestinationAddImage(d,ctx.makeImage()!,nil); CGImageDestinationFinalize(d)
