package com.yunkss.efsecure.web;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.yunkss.efsecure.core.EfSecureProperties;
import com.yunkss.efsecure.core.SecureConst;
import com.yunkss.efsecure.core.SecureCrypto;
import com.yunkss.efsecure.core.SecureKeyHolder;
import com.yunkss.efsecure.core.SecureSession;
import com.yunkss.efsecure.core.SecureSessionStore;
import org.bouncycastle.util.encoders.Hex;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.util.StreamUtils;
import org.springframework.web.filter.OncePerRequestFilter;
import org.springframework.web.util.ContentCachingResponseWrapper;

import javax.servlet.FilterChain;
import javax.servlet.ServletException;
import javax.servlet.http.HttpServletRequest;
import javax.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * 国密加密通道过滤器:
 * <ol>
 *   <li>处理握手:SM2私钥解出客户端的会话密钥,返回sessionId并用HMAC-SM3签名证明身份</li>
 *   <li>业务请求:校验会话、时间窗口、签名、nonce防重放,SM4解密请求体后交给Controller</li>
 *   <li>业务响应:SM4加密响应体并签名(签名带上请求nonce,防止响应被替换)</li>
 * </ol>
 * excludes 中的路径原样放行。Controller 代码不需要任何改动。
 *
 * @author csx
 */
public class EfSecureFilter extends OncePerRequestFilter {
    private static final Logger log = LoggerFactory.getLogger(EfSecureFilter.class);
    private static final ObjectMapper MAPPER = new ObjectMapper();

    private final EfSecureProperties properties;
    private final SecureKeyHolder keyHolder;
    private final SecureSessionStore store;

    public EfSecureFilter(EfSecureProperties properties, SecureKeyHolder keyHolder, SecureSessionStore store) {
        this.properties = properties;
        this.keyHolder = keyHolder;
        this.store = store;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String path = request.getRequestURI().substring(request.getContextPath().length());
        //1.握手
        if (path.equals(properties.getHandshakePath())) {
            handshake(request, response);
            return;
        }
        //2.排除的路径、浏览器预检请求原样放行
        if ("OPTIONS".equalsIgnoreCase(request.getMethod()) || isExcluded(path)) {
            chain.doFilter(request, response);
            return;
        }
        //3.校验协议请求头
        String sessionId = request.getHeader(SecureConst.H_SESSION);
        String timestamp = request.getHeader(SecureConst.H_TIMESTAMP);
        String nonce = request.getHeader(SecureConst.H_NONCE);
        String sign = request.getHeader(SecureConst.H_SIGN);
        if (isBlank(sessionId) || isBlank(timestamp) || isBlank(nonce) || isBlank(sign)) {
            reject(response, 400, SecureConst.ERR_BAD_REQUEST,
                    "缺少加密通道请求头(X-Ef-Session/Timestamp/Nonce/Sign),请在App中使用EfSecure.interceptor发送请求,或把该地址加入excludes");
            return;
        }
        //4.会话
        SecureSession session = store.get(sessionId);
        if (session == null) {
            reject(response, 401, SecureConst.ERR_SESSION_INVALID, "加密会话不存在或已过期,请重新握手");
            return;
        }
        //5.时间窗口
        long ts;
        try {
            ts = Long.parseLong(timestamp);
        } catch (NumberFormatException e) {
            reject(response, 400, SecureConst.ERR_BAD_REQUEST, "X-Ef-Timestamp 必须是毫秒时间戳");
            return;
        }
        long windowMillis = properties.getTimeWindow() * 1000;
        if (Math.abs(System.currentTimeMillis() - ts) > windowMillis) {
            reject(response, 403, SecureConst.ERR_TIMESTAMP, "请求时间戳超出允许范围(±" + properties.getTimeWindow() + "秒),请检查设备时间");
            return;
        }
        //6.签名
        String cipherText = StreamUtils.copyToString(request.getInputStream(), StandardCharsets.UTF_8).trim();
        String query = request.getQueryString();
        String pathAndQuery = request.getRequestURI() + (query == null || query.isEmpty() ? "" : "?" + query);
        String signStr = request.getMethod().toUpperCase() + "\n" + pathAndQuery + "\n" + timestamp + "\n" + nonce
                + "\n" + sessionId + "\n" + cipherText;
        if (!SecureCrypto.safeEquals(SecureCrypto.hmacSM3(session.getMacKey(), signStr), sign)) {
            log.warn("[ef_secure] 签名错误 {} {}", request.getMethod(), pathAndQuery);
            reject(response, 403, SecureConst.ERR_BAD_SIGN, "请求签名错误,数据可能被篡改");
            return;
        }
        //7.防重放:签名通过后才登记nonce,避免被恶意占用
        if (!store.useNonce(sessionId + ":" + nonce, windowMillis * 2)) {
            log.warn("[ef_secure] 重放请求 {} {} nonce={}", request.getMethod(), pathAndQuery, nonce);
            reject(response, 403, SecureConst.ERR_REPLAY, "重复的请求(nonce已使用),疑似重放攻击");
            return;
        }
        //8.解密请求体
        byte[] plain = new byte[0];
        if (!cipherText.isEmpty()) {
            try {
                plain = SecureCrypto.sm4Decrypt(session.getMode(), session.getEncKey(), Base64.getDecoder().decode(cipherText));
            } catch (RuntimeException e) {
                reject(response, 400, SecureConst.ERR_DECRYPT, "请求体解密失败,请确认客户端与服务端的加密模式一致");
                return;
            }
        }
        String originType = request.getHeader(SecureConst.H_CONTENT_TYPE);
        DecryptedRequestWrapper wrapper = new DecryptedRequestWrapper(request, plain,
                isBlank(originType) ? "application/json" : originType);
        //9.执行业务并加密响应
        SecureResponseWrapper cached = new SecureResponseWrapper(response);
        int status;
        byte[] body;
        String bodyType;
        try {
            chain.doFilter(wrapper, cached);
            status = cached.getStatus();
            body = cached.getContentAsByteArray();
            bodyType = cached.getContentType();
            if (cached.errorMessage != null && body.length == 0) {
                //sendError(如404)也加密返回,不交给容器的错误页
                body = MAPPER.writeValueAsBytes(errorBody(status, cached.errorMessage));
                bodyType = "application/json;charset=UTF-8";
            }
        } catch (Exception e) {
            log.error("[ef_secure] 业务处理异常 {} {}", request.getMethod(), pathAndQuery, e);
            status = 500;
            body = "{\"code\":500,\"msg\":\"服务端异常\"}".getBytes(StandardCharsets.UTF_8);
            bodyType = "application/json;charset=UTF-8";
        }
        if (response.isCommitted()) {
            //业务代码直接写出并flush了原始响应,无法再加密,客户端严格模式下会提示响应未加密
            log.warn("[ef_secure] 响应已被提前提交,无法加密 {} {}", request.getMethod(), pathAndQuery);
            return;
        }
        writeEncrypted(response, session, nonce, status, body, bodyType);
    }

    /**
     * 写出加密后的响应
     */
    private void writeEncrypted(HttpServletResponse response, SecureSession session, String requestNonce, int status,
                                byte[] body, String bodyType) throws IOException {
        String cipherText = body.length == 0 ? ""
                : Base64.getEncoder().encodeToString(SecureCrypto.sm4Encrypt(session.getMode(), session.getEncKey(), body));
        String timestamp = String.valueOf(System.currentTimeMillis());
        String nonce = SecureCrypto.randomHex(16);
        String signStr = status + "\n" + timestamp + "\n" + nonce + "\n" + requestNonce + "\n" + session.getSessionId()
                + "\n" + cipherText;
        response.resetBuffer();
        response.setStatus(status);
        response.setHeader(SecureConst.H_ENCRYPTED, "1");
        response.setHeader(SecureConst.H_TIMESTAMP, timestamp);
        response.setHeader(SecureConst.H_NONCE, nonce);
        response.setHeader(SecureConst.H_SIGN, SecureCrypto.hmacSM3(session.getMacKey(), signStr));
        response.setHeader(SecureConst.H_CONTENT_TYPE, bodyType == null ? "application/json" : bodyType);
        response.setContentType(SecureConst.CIPHER_CONTENT_TYPE);
        byte[] out = cipherText.getBytes(StandardCharsets.UTF_8);
        response.setContentLength(out.length);
        response.getOutputStream().write(out);
        response.flushBuffer();
    }

    /**
     * 处理握手
     */
    private void handshake(HttpServletRequest request, HttpServletResponse response) throws IOException {
        if (!"POST".equalsIgnoreCase(request.getMethod())) {
            reject(response, 405, SecureConst.ERR_HANDSHAKE, "握手接口只支持POST");
            return;
        }
        //1.解析握手请求
        Map<?, ?> body;
        try {
            body = MAPPER.readValue(request.getInputStream(), Map.class);
        } catch (Exception e) {
            reject(response, 400, SecureConst.ERR_HANDSHAKE, "握手请求体必须是JSON");
            return;
        }
        String key = String.valueOf(body.get("key"));
        String nonce = String.valueOf(body.get("nonce"));
        String mode = body.get("mode") == null ? SecureConst.MODE_GCM : String.valueOf(body.get("mode"));
        if (!SecureConst.MODE_GCM.equals(mode) && !SecureConst.MODE_CBC.equals(mode)) {
            reject(response, 400, SecureConst.ERR_HANDSHAKE, "不支持的加密模式:" + mode + ",只支持SM4-GCM/SM4-CBC");
            return;
        }
        if (isBlank(key) || isBlank(nonce) || "null".equals(nonce)) {
            reject(response, 400, SecureConst.ERR_HANDSHAKE, "握手参数不完整(key/nonce)");
            return;
        }
        //2.SM2私钥解出会话密钥(32字节:前16字节SM4,后16字节HMAC)
        byte[] secret;
        try {
            secret = Hex.decode(SecureCrypto.sm2Decrypt(key, keyHolder.getPrivateKey()));
        } catch (RuntimeException e) {
            secret = new byte[0];
        }
        if (secret.length != 32) {
            reject(response, 400, SecureConst.ERR_HANDSHAKE, "会话密钥解密失败:App中的serverPubKey与服务端私钥不匹配");
            return;
        }
        if (!store.useNonce("handshake:" + nonce, properties.getTimeWindow() * 2000)) {
            reject(response, 403, SecureConst.ERR_REPLAY, "重复的握手请求");
            return;
        }
        //3.创建会话
        byte[] encKey = java.util.Arrays.copyOfRange(secret, 0, 16);
        byte[] macKey = java.util.Arrays.copyOfRange(secret, 16, 32);
        String sessionId = SecureCrypto.randomHex(16);
        long expiresIn = properties.getSessionTtl();
        long serverTime = System.currentTimeMillis();
        store.save(new SecureSession(sessionId, encKey, macKey, mode, serverTime + expiresIn * 1000));
        //4.签名返回,客户端验签通过才说明服务端持有私钥
        String sign = SecureCrypto.hmacSM3(macKey, sessionId + "\n" + expiresIn + "\n" + serverTime + "\n" + nonce);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("code", 0);
        result.put("msg", "ok");
        result.put("sessionId", sessionId);
        result.put("expiresIn", expiresIn);
        result.put("serverTime", serverTime);
        result.put("sign", sign);
        writeJson(response, 200, result);
    }

    private static Map<String, Object> errorBody(int status, String msg) {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("code", status);
        result.put("msg", msg);
        return result;
    }

    /**
     * 缓存响应体,并把sendError转为普通状态码,保证错误响应也能加密
     */
    static class SecureResponseWrapper extends ContentCachingResponseWrapper {
        String errorMessage;

        SecureResponseWrapper(HttpServletResponse response) {
            super(response);
        }

        @Override
        public void sendError(int sc) {
            sendError(sc, null);
        }

        @Override
        public void sendError(int sc, String msg) {
            setStatus(sc);
            errorMessage = msg == null ? "HTTP " + sc : msg;
        }
    }

    private boolean isExcluded(String path) {
        for (String prefix : properties.getExcludes()) {
            if (prefix != null && !prefix.isEmpty() && path.startsWith(prefix)) {
                return true;
            }
        }
        return false;
    }

    private void reject(HttpServletResponse response, int status, String error, String msg) throws IOException {
        response.setHeader(SecureConst.H_ERROR, error);
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("code", status);
        result.put("error", error);
        result.put("msg", msg);
        writeJson(response, status, result);
    }

    private void writeJson(HttpServletResponse response, int status, Object data) throws IOException {
        byte[] out = MAPPER.writeValueAsBytes(data);
        response.setStatus(status);
        response.setContentType("application/json;charset=UTF-8");
        response.setContentLength(out.length);
        response.getOutputStream().write(out);
        response.flushBuffer();
    }

    private static boolean isBlank(String value) {
        return value == null || value.trim().isEmpty();
    }
}
