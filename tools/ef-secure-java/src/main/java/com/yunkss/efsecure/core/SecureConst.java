package com.yunkss.efsecure.core;

/**
 * 协议常量,与 ArkTS 端 SecureConst 一一对应
 *
 * @author csx
 */
public final class SecureConst {
    private SecureConst() {
    }

    /** 协议版本 */
    public static final String VERSION = "1";
    /** 会话ID请求头 */
    public static final String H_SESSION = "X-Ef-Session";
    /** 时间戳(毫秒) */
    public static final String H_TIMESTAMP = "X-Ef-Timestamp";
    /** 随机数 */
    public static final String H_NONCE = "X-Ef-Nonce";
    /** HMAC-SM3签名(16进制) */
    public static final String H_SIGN = "X-Ef-Sign";
    /** 原始content-type */
    public static final String H_CONTENT_TYPE = "X-Ef-Content-Type";
    /** 响应已加密标识 */
    public static final String H_ENCRYPTED = "X-Ef-Encrypted";
    /** 拒绝原因 */
    public static final String H_ERROR = "X-Ef-Error";

    /** 加密后的content-type */
    public static final String CIPHER_CONTENT_TYPE = "text/plain;charset=utf-8";

    public static final String MODE_GCM = "SM4-GCM";
    public static final String MODE_CBC = "SM4-CBC";

    /** 会话不存在或已过期,客户端会自动重新握手 */
    public static final String ERR_SESSION_INVALID = "EF_SESSION_INVALID";
    /** 缺少协议请求头 */
    public static final String ERR_BAD_REQUEST = "EF_BAD_REQUEST";
    /** 时间戳超出允许范围 */
    public static final String ERR_TIMESTAMP = "EF_TIMESTAMP";
    /** 签名错误 */
    public static final String ERR_BAD_SIGN = "EF_BAD_SIGN";
    /** 重复的nonce */
    public static final String ERR_REPLAY = "EF_REPLAY";
    /** 解密失败 */
    public static final String ERR_DECRYPT = "EF_DECRYPT";
    /** 握手失败 */
    public static final String ERR_HANDSHAKE = "EF_HANDSHAKE";
}
