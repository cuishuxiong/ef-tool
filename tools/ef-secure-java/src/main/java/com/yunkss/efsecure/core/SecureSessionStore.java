package com.yunkss.efsecure.core;

/**
 * 会话与nonce存储。默认是单机内存实现 {@link MemorySecureSessionStore};
 * 多实例部署时请自行实现本接口(如基于Redis)并注册为Spring Bean,会自动替换默认实现
 *
 * @author csx
 */
public interface SecureSessionStore {

    /**
     * 保存会话
     */
    void save(SecureSession session);

    /**
     * 获取未过期的会话,不存在或已过期返回null
     */
    SecureSession get(String sessionId);

    /**
     * 登记nonce,在ttlMillis内首次出现返回true,重复出现返回false(防重放)
     */
    boolean useNonce(String nonce, long ttlMillis);

    /**
     * 清空所有会话(演示/测试用)
     */
    void clear();
}
