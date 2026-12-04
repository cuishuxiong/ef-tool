package com.yunkss.efsecure;

import com.yunkss.efsecure.core.SecureCrypto;
import com.yunkss.efsecure.core.SecureSessionStore;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.test.web.servlet.MockMvc;

import java.nio.charset.StandardCharsets;
import java.util.Map;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNull;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;

/**
 * 加密通道全流程测试:握手、加解密、篡改、重放、时间窗、会话失效、异常响应
 */
@SpringBootTest(properties = {
        "ef.secure.private-key=" + SecureCryptoTest.TEST_PRI,
        "ef.secure.demo-enabled=true"
})
@AutoConfigureMockMvc
class EfSecureFilterTest {
    @Autowired
    MockMvc mvc;
    @Autowired
    SecureSessionStore store;

    private SecureTestClient client(String mode) throws Exception {
        SecureTestClient client = new SecureTestClient(mvc, SecureCryptoTest.TEST_PUB, mode);
        assertEquals(200, client.handshake().getStatus());
        return client;
    }

    private static Map<?, ?> json(String text) throws Exception {
        return SecureTestClient.MAPPER.readValue(text, Map.class);
    }

    @Test
    void echoGcm() throws Exception {
        SecureTestClient client = client("SM4-GCM");
        SecureTestClient.Sealed s = client.seal("POST", "/api/echo", "{\"name\":\"张三\",\"age\":18}", "application/json");
        MockHttpServletResponse res = client.send(s);
        assertEquals(200, res.getStatus());
        //响应体是密文
        assertTrue(!res.getContentAsString(StandardCharsets.UTF_8).contains("张三"));
        Map<?, ?> data = (Map<?, ?>) json(client.open(res, s.nonce)).get("data");
        assertEquals("张三", ((Map<?, ?>) data.get("body")).get("name"));
        assertEquals("application/json", data.get("contentType"));
    }

    @Test
    void echoCbc() throws Exception {
        SecureTestClient client = client("SM4-CBC");
        SecureTestClient.Sealed s = client.seal("POST", "/api/echo", "{\"mode\":\"cbc\"}", "application/json");
        MockHttpServletResponse res = client.send(s);
        assertEquals(200, res.getStatus());
        assertTrue(client.open(res, s.nonce).contains("\"mode\":\"cbc\""));
    }

    @Test
    void getWithQueryAndForm() throws Exception {
        SecureTestClient client = client("SM4-GCM");
        SecureTestClient.Sealed s = client.seal("GET", "/api/user/7?name=tom", "", null);
        MockHttpServletResponse res = client.send(s);
        assertEquals(200, res.getStatus());
        Map<?, ?> data = (Map<?, ?>) json(client.open(res, s.nonce)).get("data");
        assertEquals(7, data.get("id"));
        assertEquals("tom", data.get("name"));

        SecureTestClient.Sealed f = client.seal("POST", "/api/form", "username=%E6%9D%8E%E5%9B%9B&age=20",
                "application/x-www-form-urlencoded");
        MockHttpServletResponse fr = client.send(f);
        assertEquals(200, fr.getStatus());
        Map<?, ?> fd = (Map<?, ?>) json(client.open(fr, f.nonce)).get("data");
        assertEquals("李四", fd.get("username"));
        assertEquals(20, fd.get("age"));
    }

    @Test
    void tamperRejected() throws Exception {
        SecureTestClient client = client("SM4-GCM");
        //篡改密文
        SecureTestClient.Sealed s = client.seal("POST", "/api/echo", "{\"money\":1}", "application/json");
        s.cipher = (s.cipher.charAt(0) == 'A' ? "B" : "A") + s.cipher.substring(1);
        MockHttpServletResponse res = client.send(s);
        assertEquals(403, res.getStatus());
        assertEquals("EF_BAD_SIGN", res.getHeader("X-Ef-Error"));
        //篡改路径(把签好的请求发到别的接口)
        SecureTestClient.Sealed p = client.seal("GET", "/api/user/1", "", null);
        p.pathAndQuery = "/api/user/2";
        assertEquals("EF_BAD_SIGN", client.send(p).getHeader("X-Ef-Error"));
    }

    @Test
    void replayRejected() throws Exception {
        SecureTestClient client = client("SM4-GCM");
        SecureTestClient.Sealed s = client.seal("POST", "/api/echo", "{\"pay\":100}", "application/json");
        assertEquals(200, client.send(s).getStatus());
        MockHttpServletResponse again = client.send(s);
        assertEquals(403, again.getStatus());
        assertEquals("EF_REPLAY", again.getHeader("X-Ef-Error"));
        assertTrue(again.getContentAsString(StandardCharsets.UTF_8).contains("重放"));
    }

    @Test
    void timestampWindow() throws Exception {
        SecureTestClient client = client("SM4-GCM");
        SecureTestClient.Sealed s = client.seal("GET", "/api/user/1", "", null, System.currentTimeMillis() - 10 * 60 * 1000);
        MockHttpServletResponse res = client.send(s);
        assertEquals(403, res.getStatus());
        assertEquals("EF_TIMESTAMP", res.getHeader("X-Ef-Error"));
    }

    @Test
    void sessionInvalid() throws Exception {
        SecureTestClient client = client("SM4-GCM");
        store.clear();
        MockHttpServletResponse res = client.send(client.seal("GET", "/api/user/1", "", null));
        assertEquals(401, res.getStatus());
        assertEquals("EF_SESSION_INVALID", res.getHeader("X-Ef-Error"));
        //重新握手后恢复
        assertEquals(200, client.handshake().getStatus());
        assertEquals(200, client.send(client.seal("GET", "/api/user/1", "", null)).getStatus());
    }

    @Test
    void missingHeaders() throws Exception {
        MockHttpServletResponse res = mvc.perform(get("/api/user/1")).andReturn().getResponse();
        assertEquals(400, res.getStatus());
        assertEquals("EF_BAD_REQUEST", res.getHeader("X-Ef-Error"));
    }

    @Test
    void wrongPublicKey() throws Exception {
        SecureTestClient client = new SecureTestClient(mvc, SecureCrypto.generateSM2KeyPair()[1], "SM4-GCM");
        MockHttpServletResponse res = client.handshake();
        assertEquals(400, res.getStatus());
        assertEquals("EF_HANDSHAKE", res.getHeader("X-Ef-Error"));
        assertTrue(res.getContentAsString(StandardCharsets.UTF_8).contains("serverPubKey"));
    }

    @Test
    void excludedPathIsPlain() throws Exception {
        MockHttpServletResponse res = mvc.perform(get("/public/hello")).andReturn().getResponse();
        assertEquals(200, res.getStatus());
        assertNull(res.getHeader("X-Ef-Encrypted"));
        assertTrue(res.getContentAsString(StandardCharsets.UTF_8).contains("hello ef_secure"));
    }

    @Test
    void errorsAreEncrypted() throws Exception {
        SecureTestClient client = client("SM4-GCM");
        SecureTestClient.Sealed s = client.seal("GET", "/api/error", "", null);
        MockHttpServletResponse res = client.send(s);
        assertEquals(500, res.getStatus());
        assertEquals(500, json(client.open(res, s.nonce)).get("code"));

        SecureTestClient.Sealed n = client.seal("GET", "/api/not-exists", "", null);
        MockHttpServletResponse nr = client.send(n);
        assertEquals(404, nr.getStatus());
        assertEquals(404, json(client.open(nr, n.nonce)).get("code"));
    }

    @Test
    void responseTamperDetected() throws Exception {
        SecureTestClient client = client("SM4-GCM");
        SecureTestClient.Sealed s = client.seal("GET", "/api/user/1", "", null);
        MockHttpServletResponse res = client.send(s);
        //用别的请求的nonce校验(响应被替换)
        assertThrows(IllegalStateException.class, () -> client.open(res, SecureCrypto.randomHex(16)));
    }
}
