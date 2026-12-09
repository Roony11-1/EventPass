package io.github.roony11_1.tickets.infrastructure.messaging;

import java.io.IOException;
import java.util.concurrent.CompletionStage;

import org.eclipse.microprofile.reactive.messaging.Incoming;
import org.eclipse.microprofile.reactive.messaging.Message;

import com.fasterxml.jackson.databind.ObjectMapper;

import io.github.roony11_1.tickets.core.application.event.OrdenCreadaEvent;
import io.github.roony11_1.tickets.core.application.usecase.ProcesarOrdenCreadaUseCase;
import io.quarkus.arc.profile.UnlessBuildProfile;
import io.smallrye.mutiny.Uni;
import jakarta.enterprise.context.ApplicationScoped;
import lombok.RequiredArgsConstructor;

// En la Lambda nativa el polling lo hace el event source mapping de SQS.
@UnlessBuildProfile("lambda")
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
        catch (IOException | RuntimeException e)
        {
            return mensaje.nack(e);
        }

        // evento null (ej. payload "null") -> rechazar
        if (evento == null)
            return mensaje.nack(new IllegalArgumentException("Evento vacío"));

        // nack explícito si procesar/publicar falla; ack solo si todo OK
        return useCase.procesar(evento)
            .onItem()
            .transformToUni(ignored -> Uni.createFrom().completionStage(mensaje.ack()))
            .onFailure()
            .recoverWithUni(e -> Uni.createFrom().completionStage(mensaje.nack(e)))
            .subscribeAsCompletionStage();
    }
}
