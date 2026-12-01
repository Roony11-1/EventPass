package io.github.roony11_1.tickets.infrastructure.messaging;

import java.io.IOException;
import java.util.concurrent.CompletionStage;

import org.eclipse.microprofile.reactive.messaging.Incoming;
import org.eclipse.microprofile.reactive.messaging.Message;

import com.fasterxml.jackson.databind.ObjectMapper;

import io.github.roony11_1.tickets.core.application.event.OrdenCreadaEvent;
import io.github.roony11_1.tickets.core.application.usecase.ProcesarOrdenCreadaUseCase;
import jakarta.enterprise.context.ApplicationScoped;
import lombok.RequiredArgsConstructor;

@ApplicationScoped
@RequiredArgsConstructor
public class OrdenCreadaConsumer
{
    private final ProcesarOrdenCreadaUseCase useCase;
    private final ObjectMapper objectMapper;

    @Incoming("ordenes-creadas")
    public CompletionStage<Void> consumir(Message<byte[]> mensaje)
    {
        final OrdenCreadaEvent evento;

        try
        {
            evento = objectMapper.readValue(mensaje.getPayload(), OrdenCreadaEvent.class);
        }
        catch (IOException e)
        {
            return mensaje.nack(e);
        }

        return useCase.procesar(evento)
            .subscribeAsCompletionStage()
            .thenCompose(ignored -> mensaje.ack());
    }
}