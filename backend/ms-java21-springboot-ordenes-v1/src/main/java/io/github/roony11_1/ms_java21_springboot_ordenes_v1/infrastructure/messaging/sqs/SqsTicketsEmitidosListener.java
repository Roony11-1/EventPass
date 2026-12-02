package io.github.roony11_1.ms_java21_springboot_ordenes_v1.infrastructure.messaging.sqs;

import java.io.IOException;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

import com.fasterxml.jackson.databind.json.JsonMapper;

import io.awspring.cloud.sqs.annotation.SqsListener;
import io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.application.event.ITicketsEmitidosListener;
import io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.application.event.TicketsEmitidosEvent;
import io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.application.event.TicketsEmitidosHandler;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;

@Slf4j
@Component
@RequiredArgsConstructor
@ConditionalOnProperty(name = "messaging.broker", havingValue = "sqs")
public class SqsTicketsEmitidosListener implements ITicketsEmitidosListener
{
    private final JsonMapper jsonMapper;
    private final TicketsEmitidosHandler handler;

    @SqsListener("q.tickets.tickets-emitidos")
    @Override 
    public void consumir(byte[] payload)
    {
        final TicketsEmitidosEvent evento;
        try
        {
            evento = jsonMapper.readValue(payload, TicketsEmitidosEvent.class);
        }
        catch (IOException e)
        {
            log.error("JSON inválido en q.tickets.tickets-emitidos: {}", payload, e);
            return;
        }

        handler.handle(evento);
    }
}