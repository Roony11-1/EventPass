package io.github.roony11_1.tickets.core.application.service;

import java.time.Instant;
import java.util.List;

import io.github.roony11_1.tickets.core.domain.exception.TicketInvalidoException;
import io.github.roony11_1.tickets.core.domain.exception.TicketNoEncontradoException;
import io.github.roony11_1.tickets.core.domain.exception.TicketYaUtilizadoException;
import io.github.roony11_1.tickets.core.domain.models.Ticket;
import io.github.roony11_1.tickets.core.domain.models.TicketEstado;
import io.github.roony11_1.tickets.core.domain.repository.ITicketRepository;
import io.smallrye.mutiny.Uni;
import jakarta.enterprise.context.ApplicationScoped;
import lombok.RequiredArgsConstructor;

@ApplicationScoped
@RequiredArgsConstructor 
public class TicketService 
{
    private final ITicketRepository ticketRepository;

    public Uni<Ticket> buscarPorId(String id)
    {
        return ticketRepository.buscarPorId(id)
            .map(opt -> opt.orElseThrow(() -> new TicketNoEncontradoException(id)));
    }

    public Uni<Ticket> buscarPorCodigo(String codigo)
    {
        return ticketRepository.buscarPorCodigo(codigo)
            .map(opt -> opt.orElseThrow(() -> new TicketNoEncontradoException(codigo)));
    }

    public Uni<List<Ticket>> buscarPorOrden(String ordenId)
    {
        return ticketRepository.buscarPorOrden(ordenId);
    }

    public Uni<Ticket> validarTicket(String codigo)
    {
        return ticketRepository.buscarPorCodigo(codigo)
            .map(opt -> opt.orElseThrow(() -> new TicketNoEncontradoException(codigo)))
            .flatMap(ticket -> 
            {
                if (ticket.getEstado() != TicketEstado.EMITIDO)
                    return Uni.createFrom().failure(new TicketYaUtilizadoException(codigo));

                ticket.validar();

                return ticketRepository.guardar(ticket);
            });
    }

    public Uni<Ticket> registrarTicketEmitido(String codigo, String ordenId, long eventoId, long tipoEntradaId, Instant emittedAt)
    {
        if (codigo == null || codigo.isBlank())
            throw new TicketInvalidoException("codigo es obligatorio");

        if (ordenId == null || ordenId.isBlank())
            throw new TicketInvalidoException("ordenId es obligatorio");

        if (eventoId <= 0)
            throw new TicketInvalidoException("eventoId debe ser > 0");

        if (tipoEntradaId <= 0)
            throw new TicketInvalidoException("tipoEntradaId debe ser > 0");

        return ticketRepository.buscarPorCodigo(codigo)
            .flatMap(opt -> 
            {
                if (opt.isPresent())
                    return Uni.createFrom().item(opt.get());

                // id = null  ->  insert (no upsert por ordenId); ordenId va en el campo ordenId
                Ticket ticket = Ticket.rehidratar(null, codigo, ordenId, eventoId, tipoEntradaId, TicketEstado.EMITIDO,
                    emittedAt != null ? emittedAt : Instant.now());

                return ticketRepository.guardar(ticket);
            });
    }
}
