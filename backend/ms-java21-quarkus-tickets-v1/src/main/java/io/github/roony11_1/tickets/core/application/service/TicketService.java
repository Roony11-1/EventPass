package io.github.roony11_1.tickets.core.application.service;

import java.time.Instant;
import java.util.List;

import io.github.roony11_1.tickets.core.domain.exception.TicketInvalidoException;
import io.github.roony11_1.tickets.core.domain.exception.TicketNoEncontradoException;
import io.github.roony11_1.tickets.core.domain.exception.TicketYaUtilizadoException;
import io.github.roony11_1.tickets.core.domain.models.Ticket;
import io.github.roony11_1.tickets.core.domain.models.TicketEstado;
import io.github.roony11_1.tickets.core.domain.repository.ITicketRepository;
import jakarta.enterprise.context.ApplicationScoped;
import lombok.RequiredArgsConstructor;

@ApplicationScoped
@RequiredArgsConstructor 
public class TicketService 
{
    private final ITicketRepository ticketRepository;

    public Ticket buscarPorId(String id)
    {
        return ticketRepository.buscarPorId(id)
            .or(() -> ticketRepository.buscarPorCodigo(id))
            .orElseThrow(() -> new TicketNoEncontradoException(id));
    }

    public List<Ticket> buscarPorOrden(String ordenId)
    {
        return ticketRepository.buscarPorOrden(ordenId);
    }

    public Ticket validarTicket(String codigo)
    {
        Ticket ticket = ticketRepository.buscarPorCodigo(codigo)
            .orElseThrow(() -> new TicketNoEncontradoException(codigo));

        if (ticket.getEstado() != TicketEstado.EMITIDO)
            throw new TicketYaUtilizadoException(codigo);

        ticket.validar();

        return ticketRepository.guardar(ticket);
    }

    public Ticket registrarTicketEmitido(
        String codigo, String ordenId, long eventoId, long tipoEntradaId, Instant emittedAt)
    {
        if (codigo == null || codigo.isBlank())
            throw new TicketInvalidoException("codigo es obligatorio");
        if (ordenId == null || ordenId.isBlank())
            throw new TicketInvalidoException("ordenId es obligatorio");
        if (eventoId <= 0)
            throw new TicketInvalidoException("eventoId debe ser > 0");
        if (tipoEntradaId <= 0)
            throw new TicketInvalidoException("tipoEntradaId debe ser > 0");

        var existente = ticketRepository.buscarPorCodigo(codigo);
        if (existente.isPresent())
            return existente.get();

        Ticket ticket = Ticket.rehidratar(
            null, codigo, ordenId, eventoId, tipoEntradaId, TicketEstado.EMITIDO,
            emittedAt != null ? emittedAt : Instant.now());

        return ticketRepository.guardar(ticket);
    }
}
