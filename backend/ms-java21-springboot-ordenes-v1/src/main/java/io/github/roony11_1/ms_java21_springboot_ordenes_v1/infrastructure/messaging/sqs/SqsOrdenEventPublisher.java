package io.github.roony11_1.ms_java21_springboot_ordenes_v1.infrastructure.messaging.sqs;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

import com.fasterxml.jackson.databind.json.JsonMapper;

import io.awspring.cloud.sqs.operations.SqsTemplate;
import io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.application.event.IOrdenEventPublisher;
import io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.application.event.OrdenCreadaEvent;
import io.github.roony11_1.ms_java21_springboot_ordenes_v1.core.domain.exception.MensajeriaNoDisponibleException;
import lombok.RequiredArgsConstructor;

@Component 
@RequiredArgsConstructor 
@ConditionalOnProperty (name = "messaging.broker", havingValue = "sqs")
public class SqsOrdenEventPublisher implements IOrdenEventPublisher 
{
    private final SqsTemplate sqsTemplate;
    private final JsonMapper jsonMapper;

    @Override
    public void publicarOrdenCreada(OrdenCreadaEvent event) 
    {
        try 
        {
            String payload = jsonMapper.writeValueAsString(event);
            sqsTemplate.send(to -> to.queue("q.tickets.ordenes-creadas").payload(payload));
        } 
        catch (Exception e) 
        {
            throw new MensajeriaNoDisponibleException("no se pudo publicar orden.creada de " + event.ordenId(), e);
        }
    }
}
