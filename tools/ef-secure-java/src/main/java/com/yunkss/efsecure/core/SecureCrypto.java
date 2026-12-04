package com.yunkss.efsecure.core;

import org.bouncycastle.crypto.digests.SM3Digest;
import org.bouncycastle.crypto.engines.SM2Engine;
import org.bouncycastle.crypto.generators.ECKeyPairGenerator;
import org.bouncycastle.crypto.macs.HMac;
import org.bouncycastle.crypto.params.ECDomainParameters;
import org.bouncycastle.crypto.params.ECKeyGenerationParameters;
import org.bouncycastle.crypto.params.ECPrivateKeyParameters;
import org.bouncycastle.crypto.params.ECPublicKeyParameters;
import org.bouncycastle.crypto.params.KeyParameter;
import org.bouncycastle.crypto.params.ParametersWithRandom;
import org.bouncycastle.crypto.AsymmetricCipherKeyPair;
import org.bouncycastle.jce.ECNamedCurveTable;
import org.bouncycastle.jce.provider.BouncyCastleProvider;
import org.bouncycastle.jce.spec.ECNamedCurveParameterSpec;
import org.bouncycastle.util.encoders.Hex;

import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.IvParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import java.math.BigInteger;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.security.Security;
import java.util.Arrays;

/**
 * 国密运算:SM2(C1C3C2)、SM4-GCM/CBC、SM3、HMAC-SM3
 * 密文格式与 ArkTS 端(@yunkss/ef_secure SecureCipher)完全一致:
 * <ul>
 *   <li>SM2: C1C3C2,04开头,16进制</li>
 *   <li>SM4-GCM: IV(12字节) || 密文 || authTag(16字节)</li>
 *   <li>SM4-CBC: IV(16字节) || 密文(PKCS7填充)</li>
 * </ul>
 *
 * @author csx
 */
public final class SecureCrypto {
    private SecureCrypto() {
    }

    static {
        if (Security.getProvider(BouncyCastleProvider.PROVIDER_NAME) == null) {
            Security.addProvider(new BouncyCastleProvider());
        }
    }

    private static final SecureRandom RANDOM = new SecureRandom();
    private static final ECNamedCurveParameterSpec SM2_SPEC = ECNamedCurveTable.getParameterSpec("sm2p256v1");
    private static final ECDomainParameters SM2_DOMAIN = new ECDomainParameters(SM2_SPEC.getCurve(), SM2_SPEC.getG(),
            SM2_SPEC.getN(), SM2_SPEC.getH());

    /**
     * 生成SM2密钥对
     *
     * @return [0]私钥(64位16进制) [1]公钥(04开头130位16进制)
     */
    public static String[] generateSM2KeyPair() {
        ECKeyPairGenerator generator = new ECKeyPairGenerator();
        generator.init(new ECKeyGenerationParameters(SM2_DOMAIN, RANDOM));
        AsymmetricCipherKeyPair pair = generator.generateKeyPair();
        BigInteger d = ((ECPrivateKeyParameters) pair.getPrivate()).getD();
        byte[] q = ((ECPublicKeyParameters) pair.getPublic()).getQ().getEncoded(false);
        return new String[]{leftPad(d.toString(16), 64), Hex.toHexString(q)};
    }

    /**
     * 由私钥计算公钥
     *
     * @param privateKeyHex 64位16进制私钥
     * @return 04开头130位16进制公钥
     */
    public static String publicKeyOf(String privateKeyHex) {
        BigInteger d = new BigInteger(privateKeyHex, 16);
        return Hex.toHexString(SM2_DOMAIN.getG().multiply(d).normalize().getEncoded(false));
    }

    /**
     * SM2公钥加密,输出C1C3C2(04开头)16进制
     */
    public static String sm2Encrypt(String plain, String publicKeyHex) {
        try {
            ECPublicKeyParameters pub = new ECPublicKeyParameters(SM2_DOMAIN.getCurve().decodePoint(Hex.decode(publicKeyHex)),
                    SM2_DOMAIN);
            SM2Engine engine = new SM2Engine(SM2Engine.Mode.C1C3C2);
            engine.init(true, new ParametersWithRandom(pub, RANDOM));
            byte[] data = plain.getBytes(StandardCharsets.UTF_8);
            return Hex.toHexString(engine.processBlock(data, 0, data.length));
        } catch (Exception e) {
            throw new IllegalStateException("SM2加密失败:" + e.getMessage(), e);
        }
    }

    /**
     * SM2私钥解密C1C3C2密文(带不带04前缀均可)
     */
    public static String sm2Decrypt(String cipherHex, String privateKeyHex) {
        try {
            String hex = cipherHex.startsWith("04") ? cipherHex : "04" + cipherHex;
            byte[] data = Hex.decode(hex);
            ECPrivateKeyParameters pri = new ECPrivateKeyParameters(new BigInteger(privateKeyHex, 16), SM2_DOMAIN);
            SM2Engine engine = new SM2Engine(SM2Engine.Mode.C1C3C2);
            engine.init(false, pri);
            return new String(engine.processBlock(data, 0, data.length), StandardCharsets.UTF_8);
        } catch (Exception e) {
            throw new IllegalStateException("SM2解密失败:" + e.getMessage(), e);
        }
    }

    /**
     * SM4加密,随机IV放在密文最前面
     *
     * @param mode SM4-GCM / SM4-CBC
     */
    public static byte[] sm4Encrypt(String mode, byte[] key, byte[] plain) {
        try {
            if (SecureConst.MODE_CBC.equals(mode)) {
                byte[] iv = randomBytes(16);
                Cipher cipher = Cipher.getInstance("SM4/CBC/PKCS7Padding", BouncyCastleProvider.PROVIDER_NAME);
                cipher.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(key, "SM4"), new IvParameterSpec(iv));
                return concat(iv, cipher.doFinal(plain));
            }
            byte[] iv = randomBytes(12);
            Cipher cipher = Cipher.getInstance("SM4/GCM/NoPadding", BouncyCastleProvider.PROVIDER_NAME);
            cipher.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(key, "SM4"), new GCMParameterSpec(128, iv));
            return concat(iv, cipher.doFinal(plain));
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException("SM4加密失败:" + e.getMessage(), e);
        }
    }

    /**
     * SM4解密,格式同 sm4Encrypt
     */
    public static byte[] sm4Decrypt(String mode, byte[] key, byte[] data) {
        try {
            if (SecureConst.MODE_CBC.equals(mode)) {
                Cipher cipher = Cipher.getInstance("SM4/CBC/PKCS7Padding", BouncyCastleProvider.PROVIDER_NAME);
                cipher.init(Cipher.DECRYPT_MODE, new SecretKeySpec(key, "SM4"),
                        new IvParameterSpec(Arrays.copyOfRange(data, 0, 16)));
                return cipher.doFinal(data, 16, data.length - 16);
            }
            Cipher cipher = Cipher.getInstance("SM4/GCM/NoPadding", BouncyCastleProvider.PROVIDER_NAME);
            cipher.init(Cipher.DECRYPT_MODE, new SecretKeySpec(key, "SM4"), new GCMParameterSpec(128, data, 0, 12));
            return cipher.doFinal(data, 12, data.length - 12);
        } catch (GeneralSecurityException | RuntimeException e) {
            throw new IllegalStateException("SM4解密失败:" + e.getMessage(), e);
        }
    }

    /**
     * 固定IV的SM4-CBC(仅用于对照表演示,通道内部每次都用随机IV)
     */
    public static byte[] sm4CbcFixedIv(byte[] key, byte[] iv, byte[] plain) {
        try {
            Cipher cipher = Cipher.getInstance("SM4/CBC/PKCS7Padding", BouncyCastleProvider.PROVIDER_NAME);
            cipher.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(key, "SM4"), new IvParameterSpec(iv));
            return cipher.doFinal(plain);
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    /**
     * SM4-ECB(仅用于对照表演示)
     */
    public static byte[] sm4Ecb(byte[] key, byte[] plain) {
        try {
            Cipher cipher = Cipher.getInstance("SM4/ECB/PKCS7Padding", BouncyCastleProvider.PROVIDER_NAME);
            cipher.init(Cipher.ENCRYPT_MODE, new SecretKeySpec(key, "SM4"));
            return cipher.doFinal(plain);
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    /**
     * HMAC-SM3,返回小写16进制
     */
    public static String hmacSM3(byte[] key, String text) {
        HMac mac = new HMac(new SM3Digest());
        mac.init(new KeyParameter(key));
        byte[] data = text.getBytes(StandardCharsets.UTF_8);
        mac.update(data, 0, data.length);
        byte[] out = new byte[mac.getMacSize()];
        mac.doFinal(out, 0);
        return Hex.toHexString(out);
    }

    /**
     * SM3摘要,返回小写16进制
     */
    public static String sm3(String text) {
        SM3Digest digest = new SM3Digest();
        byte[] data = text.getBytes(StandardCharsets.UTF_8);
        digest.update(data, 0, data.length);
        byte[] out = new byte[digest.getDigestSize()];
        digest.doFinal(out, 0);
        return Hex.toHexString(out);
    }

    /**
     * 固定耗时比较签名
     */
    public static boolean safeEquals(String a, String b) {
        if (a == null || b == null) {
            return false;
        }
        return MessageDigest.isEqual(a.toLowerCase().getBytes(StandardCharsets.UTF_8),
                b.toLowerCase().getBytes(StandardCharsets.UTF_8));
    }

    public static byte[] randomBytes(int len) {
        byte[] out = new byte[len];
        RANDOM.nextBytes(out);
        return out;
    }

    public static String randomHex(int len) {
        return Hex.toHexString(randomBytes(len));
    }

    private static byte[] concat(byte[] a, byte[] b) {
        byte[] out = new byte[a.length + b.length];
        System.arraycopy(a, 0, out, 0, a.length);
        System.arraycopy(b, 0, out, a.length, b.length);
        return out;
    }

    private static String leftPad(String hex, int len) {
        StringBuilder sb = new StringBuilder(hex);
        while (sb.length() < len) {
            sb.insert(0, '0');
        }
        return sb.toString();
    }
}
