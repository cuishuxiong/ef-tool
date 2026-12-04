package com.yunkss.efsecure.core;

/**
 * 一次握手产生的会话
 *
 * @author csx
 */
public class SecureSession {
    private final String sessionId;
    /** SM4加密密钥(16字节) */
    private final byte[] encKey;
    /** HMAC-SM3签名密钥(16字节) */
    private final byte[] macKey;
    /** SM4-GCM / SM4-CBC */
    private final String mode;
    /** 过期时间(毫秒) */
    private final long expireAt;

    public SecureSession(String sessionId, byte[] encKey, byte[] macKey, String mode, long expireAt) {
        this.sessionId = sessionId;
        this.encKey = encKey;
        this.macKey = macKey;
        this.mode = mode;
        this.expireAt = expireAt;
    }

    public String getSessionId() {
        return sessionId;
    }

    public byte[] getEncKey() {
        return encKey;
    }

    public byte[] getMacKey() {
        return macKey;
    }

    public String getMode() {
        return mode;
    }

    public long getExpireAt() {
        return expireAt;
    }

    public boolean isExpired() {
        return System.currentTimeMillis() >= expireAt;
    }
}
