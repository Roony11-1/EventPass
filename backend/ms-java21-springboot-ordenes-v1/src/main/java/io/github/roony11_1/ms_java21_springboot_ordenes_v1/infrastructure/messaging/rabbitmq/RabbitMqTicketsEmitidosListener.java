package io.github.roony11_1.ms_java21_springboot_ordenes_v1.infrastructure.messaging.rabbitmq;

import org.springframework.amqp.rabbit.annotation.RabbitListener;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

import io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.application.event.ITicketsEmitidosListener;
import io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.application.event.TicketsEmitidosEvent;
import io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.application.event.TicketsEmitidosHandler;
import io.github.roony11_1.ms_java21_springboot_ordenes_v1.infrastructure.config.RabbitConfig;
import lombok.RequiredArgsConstructor;
import tools.jackson.databind.json.JsonMapper;

@Component 
@RequiredArgsConstructor 
@ConditionalOnProperty(name = "messaging.broker", havingValue = "rabbitmq", matchIfMissing = true)
public class RabbitMqTicketsEmitidosListener implements ITicketsEmitidosListener
{
    private final JsonMapper jsonMapper;
    private final TicketsEmitidosHandler handler;

    @RabbitListener(queues = RabbitConfig.Q_TICKETS_EMITIDOS)
    @Override
    public void consumir(byte[] payload)
    {
        final TicketsEmitidosEvent evento = jsonMapper.readValue(payload, TicketsEmitidosEvent.class);

        handler.handle(evento);
    }
}
