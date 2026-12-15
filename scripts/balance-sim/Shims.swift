import Foundation

// Linux 没有 simd 模块，这里补上引擎用到的几个函数（只给命令行平衡测试用）
#if !canImport(simd)
func simd_dot<T: BinaryFloatingPoint & SIMDScalar>(_ a: SIMD3<T>, _ b: SIMD3<T>) -> T { (a * b).sum() }
func simd_length<T: BinaryFloatingPoint & SIMDScalar>(_ a: SIMD3<T>) -> T where T: FloatingPoint { (a * a).sum().squareRoot() }
func simd_normalize<T: BinaryFloatingPoint & SIMDScalar>(_ a: SIMD3<T>) -> SIMD3<T> { let l = (a * a).sum().squareRoot(); return l > 0 ? a / l : a }
#endif
