package com.yunkss.efsecure;

import com.yunkss.efsecure.core.SecureCrypto;
import org.bouncycastle.util.encoders.Hex;
import org.junit.jupiter.api.Test;

import java.nio.charset.StandardCharsets;
import java.util.Base64;

import static org.junit.jupiter.api.Assertions.assertArrayEquals;
import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;

/**
 * 国密运算单元测试 + ArkTS/Java 对照表向量(README 中的对照表就是这里的数据,
 * App 端 DevVerify 的 secure回归 用同样的输入在真机上算出相同结果)
 */
class SecureCryptoTest {
    /** 对照表:测试用SM2密钥(仅用于测试,不要用于生产) */
    static final String TEST_PRI = "3425a79fbdc27ed37aec19ea64167f1b9d76fea013ab0dcb5b825919ac2d9494";
    static final String TEST_PUB = "044c109d3b699e90046ce19c13a47e74aed396582fa44a042eaec1aee0ad3081d3cad99e49f8fe6986c5c784ac6ac7c8cc7c5dd13e3d1da866832ee297400c74be";
    static final String PLAIN = "eftool国密对照 SM2/SM3/SM4 ✓";
    static final byte[] SM4_KEY = Hex.decode("0123456789abcdeffedcba9876543210");
    static final byte[] SM4_IV = Hex.decode("00112233445566778899aabbccddeeff");

    @Test
    void standardVectors() {
        //GB/T 32905 SM3 标准向量
        assertEquals("66c7f0f462eeedd9d1f2d46bdc10e4e24167c4875cf2f7a2297da02b8f4ba8e0", SecureCrypto.sm3("abc"));
        //GB/T 32907 SM4 标准向量(第一块)
        assertEquals("681edf34d206965e86b3e94f536e4246",
                Hex.toHexString(SecureCrypto.sm4Ecb(SM4_KEY, SM4_KEY)).substring(0, 32));
    }

    @Test
    void interopTable() {
        byte[] plain = PLAIN.getBytes(StandardCharsets.UTF_8);
        assertEquals("55ac1eb663f8f2323d39a9f943c10728c593de40037353ef9da29f3260416e32", SecureCrypto.sm3(PLAIN));
        assertEquals("13e35f8a543ecb7ffa4d69273f98111197c7dced41ecd442db9d9683c932b408", SecureCrypto.hmacSM3(SM4_KEY, PLAIN));
        assertEquals("13bffcb30096e881b15a0abd4a74f3bf5bd4f6a9d36a13802e9e1dafe6aa5e9c2946569cd7c92015ed779b839f24d343",
                Hex.toHexString(SecureCrypto.sm4Ecb(SM4_KEY, plain)));
        assertEquals("853de093a8b32a1e76e87a6562d5c465bcc11f389bdef078298d11215c48063b0cdbe95aa568eaa70e67764c4e0826ff",
                Hex.toHexString(SecureCrypto.sm4CbcFixedIv(SM4_KEY, SM4_IV, plain)));
        //随机IV/随机数的算法:Java 生成的固定密文,ArkTS 解密结果一致
        String gcm = "wSY7jgX6O7J9henXLHROIw1yls4v7LM8zhO+Yu/25xb++9PJGKYWWawDuF7EQ1ABuhgdpEtx/Z+WLWhGZnQ=";
        assertEquals(PLAIN, new String(SecureCrypto.sm4Decrypt("SM4-GCM", SM4_KEY, Base64.getDecoder().decode(gcm)),
                StandardCharsets.UTF_8));
        String sm2 = "04b9dc7372f5ab827e0f0dd21ae224c6525f623936ee178513190d332ffbed667e6c8a7fadfe49a9b112c3dc6746c273f55797bdf0472a01689f9bc949b09a2a0333c1799fe361ff76408307a3f7e700c10b463127047d991c583c7f5bc339e5137e3d8df7d16880e1104a64da1acd25cf9303dc304a0869bb9067ce3882f94e530bb4";
        assertEquals(PLAIN, SecureCrypto.sm2Decrypt(sm2, TEST_PRI));
        assertEquals(TEST_PUB, SecureCrypto.publicKeyOf(TEST_PRI));
    }

    @Test
    void sm2RoundTrip() {
        String[] pair = SecureCrypto.generateSM2KeyPair();
        assertEquals(64, pair[0].length());
        assertTrue(pair[1].startsWith("04") && pair[1].length() == 130);
        String cipher = SecureCrypto.sm2Encrypt("会话密钥", pair[1]);
        assertTrue(cipher.startsWith("04"));
        assertEquals("会话密钥", SecureCrypto.sm2Decrypt(cipher, pair[0]));
        //不带04前缀也能解
        assertEquals("会话密钥", SecureCrypto.sm2Decrypt(cipher.substring(2), pair[0]));
        //私钥不匹配
        assertThrows(IllegalStateException.class, () -> SecureCrypto.sm2Decrypt(cipher, SecureCrypto.generateSM2KeyPair()[0]));
    }

    @Test
    void sm4RoundTripAndTamper() {
        byte[] key = SecureCrypto.randomBytes(16);
        byte[] plain = "{\"a\":\"中文\",\"b\":1}".getBytes(StandardCharsets.UTF_8);
        for (String mode : new String[]{"SM4-GCM", "SM4-CBC"}) {
            byte[] c1 = SecureCrypto.sm4Encrypt(mode, key, plain);
            byte[] c2 = SecureCrypto.sm4Encrypt(mode, key, plain);
            //随机IV,两次密文不同
            assertTrue(!Hex.toHexString(c1).equals(Hex.toHexString(c2)));
            assertArrayEquals(plain, SecureCrypto.sm4Decrypt(mode, key, c1));
        }
        //GCM篡改一个字节即解密失败
        byte[] gcm = SecureCrypto.sm4Encrypt("SM4-GCM", key, plain);
        gcm[gcm.length - 1] ^= 1;
        assertThrows(IllegalStateException.class, () -> SecureCrypto.sm4Decrypt("SM4-GCM", key, gcm));
    }
}
