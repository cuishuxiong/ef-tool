package com.yunkss.efsecure.core;

import org.springframework.boot.context.properties.ConfigurationProperties;

import java.util.ArrayList;
import java.util.List;

/**
 * 配置项,前缀 ef.secure
 *
 * @author csx
 */
@ConfigurationProperties(prefix = "ef.secure")
public class EfSecureProperties {
    /** 握手地址(不含上下文路径) */
    private String handshakePath = "/secure/handshake";
    /** 不加密的路径前缀(不含上下文路径) */
    private List<String> excludes = new ArrayList<>();
    /** 会话有效期(秒) */
    private long sessionTtl = 1800;
    /** 请求时间戳允许的误差(秒) */
    private long timeWindow = 300;
    /** SM2私钥,64位16进制 */
    private String privateKey;
    /** SM2公钥,04开头130位16进制;不填时由私钥计算 */
    private String publicKey;
    /** 未配置密钥时,自动生成的测试密钥保存位置 */
    private String keyFile = "./data/ef-secure-sm2.key";
    /** 是否开启演示接口 */
    private boolean demoEnabled = false;

    public String getHandshakePath() {
        return handshakePath;
    }

    public void setHandshakePath(String handshakePath) {
        this.handshakePath = handshakePath;
    }

    public List<String> getExcludes() {
        return excludes;
    }

    public void setExcludes(List<String> excludes) {
        this.excludes = excludes;
    }

    public long getSessionTtl() {
        return sessionTtl;
    }

    public void setSessionTtl(long sessionTtl) {
        this.sessionTtl = sessionTtl;
    }

    public long getTimeWindow() {
        return timeWindow;
    }

    public void setTimeWindow(long timeWindow) {
        this.timeWindow = timeWindow;
    }

    public String getPrivateKey() {
        return privateKey;
    }

    public void setPrivateKey(String privateKey) {
        this.privateKey = privateKey;
    }

    public String getPublicKey() {
        return publicKey;
    }

    public void setPublicKey(String publicKey) {
        this.publicKey = publicKey;
    }

    public String getKeyFile() {
        return keyFile;
    }

    public void setKeyFile(String keyFile) {
        this.keyFile = keyFile;
    }

    public boolean isDemoEnabled() {
        return demoEnabled;
    }

    public void setDemoEnabled(boolean demoEnabled) {
        this.demoEnabled = demoEnabled;
    }
}
