package com.yunkss.efsecure.web;

import com.yunkss.efsecure.core.EfSecureProperties;
import com.yunkss.efsecure.core.MemorySecureSessionStore;
import com.yunkss.efsecure.core.SecureKeyHolder;
import com.yunkss.efsecure.core.SecureSessionStore;
import org.springframework.boot.autoconfigure.condition.ConditionalOnMissingBean;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.boot.web.servlet.FilterRegistrationBean;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.Ordered;

/**
 * 注册加密通道过滤器。复制 core + web 两个包到自己的项目即可接入
 *
 * @author csx
 */
@Configuration
@EnableConfigurationProperties(EfSecureProperties.class)
public class EfSecureConfiguration {

    @Bean
    @ConditionalOnMissingBean
    public SecureSessionStore secureSessionStore() {
        return new MemorySecureSessionStore();
    }

    @Bean
    public SecureKeyHolder secureKeyHolder(EfSecureProperties properties) {
        return new SecureKeyHolder(properties);
    }

    @Bean
    public FilterRegistrationBean<EfSecureFilter> efSecureFilter(EfSecureProperties properties, SecureKeyHolder keyHolder,
                                                                 SecureSessionStore store) {
        FilterRegistrationBean<EfSecureFilter> bean = new FilterRegistrationBean<>(
                new EfSecureFilter(properties, keyHolder, store));
        bean.addUrlPatterns("/*");
        //尽量靠前,但在字符编码过滤器之后
        bean.setOrder(Ordered.HIGHEST_PRECEDENCE + 100);
        bean.setName("efSecureFilter");
        return bean;
    }
}
