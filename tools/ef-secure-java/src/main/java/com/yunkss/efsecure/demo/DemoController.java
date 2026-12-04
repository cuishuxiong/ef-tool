package com.yunkss.efsecure.demo;

import com.yunkss.efsecure.core.EfSecureProperties;
import com.yunkss.efsecure.core.SecureKeyHolder;
import com.yunkss.efsecure.core.SecureSessionStore;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import javax.servlet.http.HttpServletRequest;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * 示例接口:业务代码和普通接口完全一样,加解密由 EfSecureFilter 自动完成
 *
 * @author csx
 */
@RestController
public class DemoController {
    private final SecureKeyHolder keyHolder;
    private final SecureSessionStore store;
    private final EfSecureProperties properties;

    public DemoController(SecureKeyHolder keyHolder, SecureSessionStore store, EfSecureProperties properties) {
        this.keyHolder = keyHolder;
        this.store = store;
        this.properties = properties;
    }

    /**
     * JSON回显(加密)
     */
    @PostMapping("/api/echo")
    public Map<String, Object> echo(@RequestBody Map<String, Object> body, HttpServletRequest request) {
        Map<String, Object> data = new LinkedHashMap<>();
        data.put("method", request.getMethod());
        data.put("contentType", request.getContentType());
        data.put("body", body);
        return ok(data);
    }

    /**
     * GET + 路径参数 + URL参数(加密响应)
     */
    @GetMapping("/api/user/{id}")
    public Map<String, Object> user(@PathVariable("id") long id, @RequestParam(value = "name", required = false) String name) {
        Map<String, Object> data = new LinkedHashMap<>();
        data.put("id", id);
        data.put("name", name);
        data.put("mobile", "138****8888");
        return ok(data);
    }

    /**
     * 普通表单(加密)
     */
    @PostMapping("/api/form")
    public Map<String, Object> form(@RequestParam("username") String username, @RequestParam("age") int age) {
        Map<String, Object> data = new LinkedHashMap<>();
        data.put("username", username);
        data.put("age", age);
        return ok(data);
    }

    /**
     * 业务异常:会以加密的500响应返回
     */
    @GetMapping("/api/error")
    public Map<String, Object> error() {
        throw new IllegalStateException("示例异常");
    }

    /**
     * 不加密的公开接口(在excludes中)
     */
    @GetMapping("/public/hello")
    public Map<String, Object> hello() {
        return ok("hello ef_secure");
    }

    /**
     * 演示用:获取服务端公钥。生产环境请把公钥内置在App里,不要通过接口下发
     */
    @GetMapping("/public/demo/pubKey")
    public ResponseEntity<Map<String, Object>> pubKey() {
        if (!properties.isDemoEnabled()) {
            return ResponseEntity.notFound().build();
        }
        return ResponseEntity.ok(ok(keyHolder.getPublicKey()));
    }

    /**
     * 演示用:清空所有会话,模拟服务端重启,验证App自动重新握手
     */
    @PostMapping("/public/demo/expireSessions")
    public ResponseEntity<Map<String, Object>> expireSessions() {
        if (!properties.isDemoEnabled()) {
            return ResponseEntity.notFound().build();
        }
        store.clear();
        return ResponseEntity.ok(ok("sessions cleared"));
    }

    private static Map<String, Object> ok(Object data) {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("code", 0);
        result.put("msg", "ok");
        result.put("data", data);
        return result;
    }
}
