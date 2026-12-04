package com.yunkss.efsecure.core;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.List;

/**
 * 服务端SM2密钥。优先使用配置的私钥;没有配置时读取key-file,文件也不存在则自动生成(仅适合开发测试)
 *
 * @author csx
 */
public class SecureKeyHolder {
    private static final Logger log = LoggerFactory.getLogger(SecureKeyHolder.class);

    private final String privateKey;
    private final String publicKey;

    public SecureKeyHolder(EfSecureProperties properties) {
        String pri = trim(properties.getPrivateKey());
        if (pri.isEmpty()) {
            pri = loadOrGenerate(properties.getKeyFile());
        }
        if (!pri.matches("[0-9a-fA-F]{64}")) {
            throw new IllegalStateException("ef.secure.private-key 必须是64位16进制的SM2私钥");
        }
        this.privateKey = pri.toLowerCase();
        String pub = SecureCrypto.publicKeyOf(this.privateKey);
        String configured = trim(properties.getPublicKey());
        if (!configured.isEmpty() && !configured.equalsIgnoreCase(pub)) {
            throw new IllegalStateException("ef.secure.public-key 与 private-key 不匹配,请检查配置(公钥可以不填,会自动由私钥计算)");
        }
        this.publicKey = pub;
        log.info("[ef_secure] SM2公钥(填到App的 EfSecure.interceptor 的 serverPubKey): {}", publicKey);
    }

    private static String loadOrGenerate(String keyFile) {
        Path path = Paths.get(keyFile);
        try {
            if (Files.exists(path)) {
                List<String> lines = Files.readAllLines(path, StandardCharsets.UTF_8);
                for (String line : lines) {
                    String value = line.trim();
                    if (value.startsWith("private=")) {
                        return value.substring("private=".length());
                    }
                }
                throw new IllegalStateException("密钥文件格式不正确:" + path.toAbsolutePath());
            }
            String[] pair = SecureCrypto.generateSM2KeyPair();
            if (path.getParent() != null) {
                Files.createDirectories(path.getParent());
            }
            Files.write(path, ("private=" + pair[0] + "\npublic=" + pair[1] + "\n").getBytes(StandardCharsets.UTF_8));
            log.warn("[ef_secure] 未配置 ef.secure.private-key,已自动生成测试密钥并保存到 {} (仅限开发测试,生产环境请配置私钥且不要提交到Git)",
                    path.toAbsolutePath());
            return pair[0];
        } catch (IOException e) {
            throw new IllegalStateException("读取/生成SM2密钥失败:" + e.getMessage(), e);
        }
    }

    private static String trim(String value) {
        return value == null ? "" : value.trim();
    }

    public String getPrivateKey() {
        return privateKey;
    }

    public String getPublicKey() {
        return publicKey;
    }
}
