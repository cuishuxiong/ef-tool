package com.yunkss.efsecure;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.yunkss.efsecure.core.SecureCrypto;
import org.bouncycastle.util.encoders.Hex;
import org.springframework.http.MediaType;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.request.MockHttpServletRequestBuilder;

import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.Map;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.request;

/**
 * 测试用的Java客户端,按协议文档实现,与 ArkTS EfSecureInterceptor 逻辑一致
 */
class SecureTestClient {
    static final ObjectMapper MAPPER = new ObjectMapper();
    final MockMvc mvc;
    final String pubKey;
    final String mode;
    String sessionId;
    byte[] encKey;
    byte[] macKey;

    SecureTestClient(MockMvc mvc, String pubKey, String mode) {
        this.mvc = mvc;
        this.pubKey = pubKey;
        this.mode = mode;
    }

    /**
     * 握手,返回原始响应
     */
    MockHttpServletResponse handshake() throws Exception {
        byte[] secret = SecureCrypto.randomBytes(32);
        String nonce = SecureCrypto.randomHex(16);
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("v", "1");
        body.put("mode", mode);
        body.put("key", SecureCrypto.sm2Encrypt(Hex.toHexString(secret), pubKey));
        body.put("nonce", nonce);
        MockHttpServletResponse res = mvc.perform(post("/secure/handshake").contentType(MediaType.APPLICATION_JSON)
                .content(MAPPER.writeValueAsBytes(body))).andReturn().getResponse();
        if (res.getStatus() == 200) {
            Map<?, ?> result = MAPPER.readValue(res.getContentAsByteArray(), Map.class);
            byte[] mac = Arrays.copyOfRange(secret, 16, 32);
            String expect = SecureCrypto.hmacSM3(mac, result.get("sessionId") + "\n" + result.get("expiresIn") + "\n"
                    + result.get("serverTime") + "\n" + nonce);
            if (!expect.equals(result.get("sign"))) {
                throw new IllegalStateException("握手签名校验失败");
            }
            sessionId = String.valueOf(result.get("sessionId"));
            encKey = Arrays.copyOfRange(secret, 0, 16);
            macKey = mac;
        }
        return res;
    }

    /**
     * 构造加密请求
     */
    Sealed seal(String method, String pathAndQuery, String plain, String contentType, long timestamp) {
        String nonce = SecureCrypto.randomHex(16);
        String cipher = plain == null || plain.isEmpty() ? ""
                : Base64.getEncoder().encodeToString(SecureCrypto.sm4Encrypt(mode, encKey, plain.getBytes(StandardCharsets.UTF_8)));
        String signStr = method + "\n" + pathAndQuery + "\n" + timestamp + "\n" + nonce + "\n" + sessionId + "\n" + cipher;
        Sealed sealed = new Sealed();
        sealed.method = method;
        sealed.pathAndQuery = pathAndQuery;
        sealed.nonce = nonce;
        sealed.timestamp = String.valueOf(timestamp);
        sealed.cipher = cipher;
        sealed.sign = SecureCrypto.hmacSM3(macKey, signStr);
        sealed.contentType = contentType;
        sealed.sessionId = sessionId;
        return sealed;
    }

    Sealed seal(String method, String pathAndQuery, String plain, String contentType) {
        return seal(method, pathAndQuery, plain, contentType, System.currentTimeMillis());
    }

    MockHttpServletResponse send(Sealed s) throws Exception {
        MockHttpServletRequestBuilder builder = request(s.method, java.net.URI.create(s.pathAndQuery))
                .header("X-Ef-Session", s.sessionId)
                .header("X-Ef-Timestamp", s.timestamp)
                .header("X-Ef-Nonce", s.nonce)
                .header("X-Ef-Sign", s.sign);
        if (!s.cipher.isEmpty()) {
            builder.contentType("text/plain;charset=utf-8").header("X-Ef-Content-Type", s.contentType)
                    .content(s.cipher.getBytes(StandardCharsets.UTF_8));
        }
        return mvc.perform(builder).andReturn().getResponse();
    }

    /**
     * 验签并解密响应
     */
    String open(MockHttpServletResponse res, String requestNonce) throws Exception {
        if (!"1".equals(res.getHeader("X-Ef-Encrypted"))) {
            throw new IllegalStateException("响应未加密:" + res.getContentAsString(StandardCharsets.UTF_8));
        }
        String cipher = res.getContentAsString(StandardCharsets.UTF_8);
        String signStr = res.getStatus() + "\n" + res.getHeader("X-Ef-Timestamp") + "\n" + res.getHeader("X-Ef-Nonce")
                + "\n" + requestNonce + "\n" + sessionId + "\n" + cipher;
        if (!SecureCrypto.hmacSM3(macKey, signStr).equals(res.getHeader("X-Ef-Sign"))) {
            throw new IllegalStateException("响应验签失败");
        }
        if (cipher.isEmpty()) {
            return "";
        }
        return new String(SecureCrypto.sm4Decrypt(mode, encKey, Base64.getDecoder().decode(cipher)), StandardCharsets.UTF_8);
    }

    static class Sealed {
        String method;
        String pathAndQuery;
        String nonce;
        String timestamp;
        String cipher;
        String sign;
        String contentType;
        String sessionId;
    }
}
