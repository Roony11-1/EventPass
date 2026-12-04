package io.github.roony11_1.ms_java21_springboot_ordenes_v1.infrastructure.messaging.sqs;

import java.nio.charset.StandardCharsets;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

import io.awspring.cloud.sqs.annotation.SqsListener;
import io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.application.event.ITicketsEmitidosListener;
import io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.application.event.TicketsEmitidosEvent;
import io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.application.event.TicketsEmitidosHandler;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import tools.jackson.core.JacksonException;
import tools.jackson.databind.json.JsonMapper;

@Slf4j
@Component
@RequiredArgsConstructor
@ConditionalOnProperty(name = "messaging.broker", havingValue = "sqs")
public class SqsTicketsEmitidosListener implements ITicketsEmitidosListener
{
    private final JsonMapper jsonMapper;
    private final TicketsEmitidosHandler handler;

    // Spring Cloud AWS entrega el cuerpo del mensaje como String; byte[] no se puede
    // deserializar desde un objeto JSON.
    @SqsListener("q-tickets-tickets-emitidos")
    public void recibir(String payload)
    {
        consumir(payload.getBytes(StandardCharsets.UTF_8));
    }

    @Override
    public void consumir(byte[] payload)
    {
        final TicketsEmitidosEvent evento;

        try 
        {
            evento = jsonMapper.readValue(payload, TicketsEmitidosEvent.class);
        } 
        catch (JacksonException e) 
        {
            log.error("JSON inválido en q-tickets-tickets-emitidos", e);
            return;   // no relanzar: SQS borra el mensaje con ON_SUCCESS
        }
        
        handler.handle(evento);
    }
}