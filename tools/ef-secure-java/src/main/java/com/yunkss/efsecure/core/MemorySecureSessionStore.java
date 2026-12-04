package com.yunkss.efsecure.core;

import java.util.Map;
import java.util.concurrent.ConcurrentHashMap;

/**
 * 单机内存版会话存储,过期数据每分钟最多清理一次
 *
 * @author csx
 */
public class MemorySecureSessionStore implements SecureSessionStore {
    private final Map<String, SecureSession> sessions = new ConcurrentHashMap<>();
    /** nonce -> 过期时间 */
    private final Map<String, Long> nonces = new ConcurrentHashMap<>();
    private volatile long lastPurge = System.currentTimeMillis();

    @Override
    public void save(SecureSession session) {
        purgeIfNeeded();
        sessions.put(session.getSessionId(), session);
    }

    @Override
    public SecureSession get(String sessionId) {
        if (sessionId == null) {
            return null;
        }
        SecureSession session = sessions.get(sessionId);
        if (session == null || session.isExpired()) {
            sessions.remove(sessionId);
            return null;
        }
        return session;
    }

    @Override
    public boolean useNonce(String nonce, long ttlMillis) {
        purgeIfNeeded();
        long now = System.currentTimeMillis();
        Long previous = nonces.putIfAbsent(nonce, now + ttlMillis);
        if (previous == null) {
            return true;
        }
        if (previous < now) {
            //已过期的旧记录,重新登记
            return nonces.replace(nonce, previous, now + ttlMillis);
        }
        return false;
    }

    @Override
    public void clear() {
        sessions.clear();
    }

    private void purgeIfNeeded() {
        long now = System.currentTimeMillis();
        if (now - lastPurge < 60_000) {
            return;
        }
        lastPurge = now;
        sessions.values().removeIf(SecureSession::isExpired);
        nonces.values().removeIf(expireAt -> expireAt < now);
    }
}
