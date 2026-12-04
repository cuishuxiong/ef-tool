package com.yunkss.efsecure;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;

/**
 * ef_secure 国密加密通道 Java 服务端示例
 * 启动: mvn spring-boot:run  (端口 18093)
 *
 * @author csx
 */
@SpringBootApplication
public class EfSecureApplication {

    public static void main(String[] args) {
        SpringApplication.run(EfSecureApplication.class, args);
    }
}
