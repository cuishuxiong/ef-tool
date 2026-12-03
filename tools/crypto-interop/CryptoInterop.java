/**
 * ef_crypto 与 Java(BouncyCastle) 互通测试。
 *
 *   gen    <fixtures.json>             生成 Java 侧的密钥、密文、签名,供设备端解密/验签
 *   verify <fixtures.json> <result.json> 校验设备端回传的密文和签名
 *
 * 运行(JDK 11+,单文件直接运行):
 *   java -cp bcprov-jdk18on-1.76.jar tools/crypto-interop/CryptoInterop.java gen tools/mock-server/crypto-fixtures.json
 */
import org.bouncycastle.crypto.engines.SM2Engine;
import org.bouncycastle.crypto.params.ECDomainParameters;
import org.bouncycastle.crypto.params.ECPrivateKeyParameters;
import org.bouncycastle.crypto.params.ECPublicKeyParameters;
import org.bouncycastle.crypto.params.ParametersWithRandom;
import org.bouncycastle.jce.ECNamedCurveTable;
import org.bouncycastle.jce.provider.BouncyCastleProvider;
import org.bouncycastle.jce.spec.ECNamedCurveParameterSpec;
import org.bouncycastle.jcajce.provider.asymmetric.ec.BCECPrivateKey;
import org.bouncycastle.jcajce.provider.asymmetric.ec.BCECPublicKey;
import org.bouncycastle.util.encoders.Hex;

import javax.crypto.Cipher;
import javax.crypto.spec.GCMParameterSpec;
import javax.crypto.spec.IvParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import java.math.BigInteger;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.*;
import java.security.spec.ECGenParameterSpec;
import java.security.spec.X509EncodedKeySpec;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

public class CryptoInterop {
    static final String PLAIN = "eftool 3.0 国密互通测试 SM2/AES ✓";
    static final String AES_KEY = "eftool-aes256-key-0123456789abcd"; // 32 字符 utf8
    static final String AES_IV = "eftool-iv-123456";                   // 16 字符 utf8
    static final ECNamedCurveParameterSpec SM2 = ECNamedCurveTable.getParameterSpec("sm2p256v1");
    static final ECDomainParameters DOMAIN = new ECDomainParameters(SM2.getCurve(), SM2.getG(), SM2.getN(), SM2.getH());

    public static void main(String[] args) throws Exception {
        Security.addProvider(new BouncyCastleProvider());
        if ("gen".equals(args[0])) {
            gen(Path.of(args[1]));
        } else {
            System.exit(verify(Path.of(args[1]), Path.of(args[2])) ? 0 : 1);
        }
    }

    static void gen(Path out) throws Exception {
        KeyPairGenerator kpg = KeyPairGenerator.getInstance("EC", "BC");
        kpg.initialize(new ECGenParameterSpec("sm2p256v1"));
        KeyPair kp = kpg.generateKeyPair();
        BCECPublicKey pub = (BCECPublicKey) kp.getPublic();
        BCECPrivateKey pri = (BCECPrivateKey) kp.getPrivate();
        String pubHex = Hex.toHexString(pub.getQ().getEncoded(false));
        String priHex = String.format("%064x", pri.getD());

        SM2Engine engine = new SM2Engine(SM2Engine.Mode.C1C3C2);
        engine.init(true, new ParametersWithRandom(new ECPublicKeyParameters(pub.getQ(), DOMAIN), new SecureRandom()));
        byte[] plain = PLAIN.getBytes(StandardCharsets.UTF_8);
        String sm2Cipher = Hex.toHexString(engine.processBlock(plain, 0, plain.length));

        Signature signer = Signature.getInstance("SM3withSM2", "BC");
        signer.initSign(pri);
        signer.update(plain);
        String sm2Sign = Hex.toHexString(signer.sign());

        Cipher cbc = Cipher.getInstance("AES/CBC/PKCS5Padding");
        cbc.init(Cipher.ENCRYPT_MODE, aesKey(), new IvParameterSpec(AES_IV.getBytes(StandardCharsets.UTF_8)));
        String aesCbc = Hex.toHexString(cbc.doFinal(plain));

        byte[] iv = new byte[12];
        new SecureRandom().nextBytes(iv);
        Cipher gcm = Cipher.getInstance("AES/GCM/NoPadding");
        gcm.init(Cipher.ENCRYPT_MODE, aesKey(), new GCMParameterSpec(128, iv));
        String aesGcm = Hex.toHexString(iv) + Hex.toHexString(gcm.doFinal(plain));

        Map<String, String> m = new LinkedHashMap<>();
        m.put("plain", PLAIN);
        m.put("sm2Pub", pubHex);
        m.put("sm2Pri", priHex);
        m.put("sm2Cipher", sm2Cipher);
        m.put("sm2Sign", sm2Sign);
        m.put("aesKey", AES_KEY);
        m.put("aesIv", AES_IV);
        m.put("aesCbc", aesCbc);
        m.put("aesGcm", aesGcm);
        StringBuilder sb = new StringBuilder("{\n");
        int i = 0;
        for (Map.Entry<String, String> e : m.entrySet()) {
            sb.append("  \"").append(e.getKey()).append("\": \"").append(e.getValue()).append('"')
              .append(++i < m.size() ? ",\n" : "\n");
        }
        Files.writeString(out, sb.append("}\n").toString());
        System.out.println("fixtures written: " + out);
    }

    static boolean verify(Path fixtures, Path result) throws Exception {
        Map<String, String> f = readJson(Files.readString(fixtures));
        Map<String, String> r = readJson(Files.readString(result));
        byte[] plain = f.get("plain").getBytes(StandardCharsets.UTF_8);
        boolean all = true;

        // 1. 设备 SM2 C1C3C2 密文(用 Java 公钥加密) -> Java 私钥解密
        try {
            ECPrivateKeyParameters priParams = new ECPrivateKeyParameters(new BigInteger(f.get("sm2Pri"), 16), DOMAIN);
            SM2Engine engine = new SM2Engine(SM2Engine.Mode.C1C3C2);
            engine.init(false, priParams);
            byte[] c = Hex.decode(r.get("sm2Cipher"));
            String dec = new String(engine.processBlock(c, 0, c.length), StandardCharsets.UTF_8);
            all &= report("Java解密设备SM2(C1C3C2)", dec.equals(f.get("plain")), dec);
        } catch (Exception e) {
            all &= report("Java解密设备SM2(C1C3C2)", false, e.toString());
        }
        // 2. 设备 SM2 签名 -> Java 验签
        all &= report("Java验证设备SM2签名", verifySig("SM3withSM2", "EC", r.get("sm2DevicePub"), r.get("sm2Sign"), plain), "");
        // 3. 设备 RSA2048 签名 -> Java 验签
        all &= report("Java验证设备RSA签名", verifySig("SHA256withRSA", "RSA", r.get("rsaPub"), r.get("rsaSign"), plain), "");
        // 4. 设备 AES-GCM -> Java 解密
        try {
            byte[] g = Hex.decode(r.get("aesGcm"));
            Cipher gcm = Cipher.getInstance("AES/GCM/NoPadding");
            gcm.init(Cipher.DECRYPT_MODE, aesKey(), new GCMParameterSpec(128, g, 0, 12));
            String dec = new String(gcm.doFinal(g, 12, g.length - 12), StandardCharsets.UTF_8);
            all &= report("Java解密设备AES-GCM", dec.equals(f.get("plain")), dec);
        } catch (Exception e) {
            all &= report("Java解密设备AES-GCM", false, e.toString());
        }
        // 5. 设备 AES-CBC 与 Java 结果一致
        all &= report("设备AES-CBC与Java一致", f.get("aesCbc").equals(r.get("aesCbc")), r.get("aesCbc"));
        System.out.println(all ? "Java侧全部通过" : "Java侧存在失败项");
        return all;
    }

    static boolean verifySig(String alg, String keyAlg, String pubHex, String sigHex, byte[] plain) {
        try {
            PublicKey pk = KeyFactory.getInstance(keyAlg, "BC").generatePublic(new X509EncodedKeySpec(Hex.decode(pubHex)));
            Signature v = Signature.getInstance(alg, "BC");
            v.initVerify(pk);
            v.update(plain);
            return v.verify(Hex.decode(sigHex));
        } catch (Exception e) {
            System.out.println("  " + alg + " 异常: " + e);
            return false;
        }
    }

    static SecretKeySpec aesKey() {
        return new SecretKeySpec(AES_KEY.getBytes(StandardCharsets.UTF_8), "AES");
    }

    static boolean report(String name, boolean ok, String detail) {
        System.out.println((ok ? "PASS " : "FAIL ") + name + (detail.isEmpty() ? "" : " " + detail));
        return ok;
    }

    static Map<String, String> readJson(String json) {
        Map<String, String> m = new LinkedHashMap<>();
        Matcher mt = Pattern.compile("\"(\\w+)\"\\s*:\\s*\"((?:[^\"\\\\]|\\\\.)*)\"").matcher(json);
        while (mt.find()) {
            m.put(mt.group(1), mt.group(2));
        }
        return m;
    }
}
