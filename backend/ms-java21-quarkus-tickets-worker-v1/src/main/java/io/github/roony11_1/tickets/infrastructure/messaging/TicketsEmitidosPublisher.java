package io.github.roony11_1.tickets.infrastructure.messaging;

import java.util.concurrent.CompletionStage;

import org.eclipse.microprofile.reactive.messaging.Channel;
import org.eclipse.microprofile.reactive.messaging.Message;

import io.github.roony11_1.tickets.core.application.event.ITicketEmitidosPublisher;
import io.github.roony11_1.tickets.core.application.event.TicketsEmitidosEvent;
import io.smallrye.reactive.messaging.MutinyEmitter;
import jakarta.enterprise.context.ApplicationScoped;
import lombok.RequiredArgsConstructor;

@ApplicationScoped
@RequiredArgsConstructor
public class TicketsEmitidosPublisher implements ITicketEmitidosPublisher
{
    @Channel("tickets-emitidos")
    MutinyEmitter<TicketsEmitidosEvent> emitter;

    @Override
    public CompletionStage<Void> publicar(TicketsEmitidosEvent evento)
    {
        return emitter.sendMessage(Message.of(evento))
            .subscribeAsCompletionStage();
    }
}