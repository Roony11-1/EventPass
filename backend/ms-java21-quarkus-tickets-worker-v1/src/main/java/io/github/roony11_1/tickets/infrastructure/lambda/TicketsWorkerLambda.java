package io.github.roony11_1.tickets.infrastructure.lambda;

import java.time.Instant;
import java.util.List;
import java.util.Map;

import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.jboss.logging.Logger;

import com.amazonaws.services.lambda.runtime.Context;
import com.amazonaws.services.lambda.runtime.RequestHandler;
import com.fasterxml.jackson.databind.ObjectMapper;

import io.github.roony11_1.tickets.core.application.event.OrdenCreadaEvent;
import io.github.roony11_1.tickets.core.application.event.TicketsEmitidosEvent;
import io.github.roony11_1.tickets.core.domain.OrdenCreadaProcesor;
import io.quarkus.arc.profile.IfBuildProfile;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.inject.Named;
import software.amazon.awssdk.services.sqs.SqsClient;

/**
 * Entrada del worker cuando corre como AWS Lambda nativa (runtime provided.al2023).
 *
 * <p>La Lambda se dispara por el event source mapping de SQS. En este modo NO se
 * usa el consumidor reactivo ({@code @Incoming}) porque Lambda ya hace el polling:
 * el evento llega completo en {@code Records} y aqui se procesa cada registro.</p>
 *
 * <p>El fanout de {@code tickets.emitidos} se hace publicando el mismo body en
 * las dos colas de salida (SQS no tiene fanout como el topic de RabbitMQ).</p>
 */
@Named("tickets-worker")
@ApplicationScoped
@IfBuildProfile("lambda")
public class TicketsWorkerLambda implements RequestHandler<Map<String, Object>, Void>
{
    private static final Logger LOG = Logger.getLogger(TicketsWorkerLambda.class);

    private final ObjectMapper objectMapper;
    private final OrdenCreadaProcesor procesor;
    private final SqsClient sqs;

    @ConfigProperty(name = "worker.out.tickets")
    String outQueueTickets;

    @ConfigProperty(name = "worker.out.ordenes")
    String outQueueOrdenes;

    @Inject
    public TicketsWorkerLambda(ObjectMapper objectMapper, OrdenCreadaProcesor procesor, SqsClient sqs)
    {
        this.objectMapper = objectMapper;
        this.procesor = procesor;
        this.sqs = sqs;
    }

    @Override
    @SuppressWarnings("unchecked")
    public Void handleRequest(Map<String, Object> event, Context context)
    {
        try
        {
            Object rawRecords = event.get("Records");
            if (!(rawRecords instanceof List<?> records) || records.isEmpty())
                throw new IllegalArgumentException("Evento Lambda sin 'Records'");

            for (Object raw : records)
            {
                if (!(raw instanceof Map<?, ?> record))
                    throw new IllegalArgumentException("Registro SQS invalido");

                Object body = record.get("body");
                if (body == null)
                    throw new IllegalArgumentException("Registro SQS sin body");

                OrdenCreadaEvent orden = objectMapper.readValue(body.toString(), OrdenCreadaEvent.class);
                List<TicketsEmitidosEvent.TicketEmitido> tickets = procesor.procesar(orden);

                if (tickets.isEmpty())
                {
                    LOG.infof("Orden %s sin tickets; nada que emitir", orden.ordenId());
                    continue;
                }

                TicketsEmitidosEvent salida = new TicketsEmitidosEvent(
                    orden.ordenId(),
                    orden.eventoId(),
                    tickets,
                    Instant.now()
                );
                String json = objectMapper.writeValueAsString(salida);

                sqs.sendMessage(builder -> builder.queueUrl(outQueueTickets).messageBody(json));
                sqs.sendMessage(builder -> builder.queueUrl(outQueueOrdenes).messageBody(json));

                LOG.infof("Orden %s: %d tickets emitidos a 2 colas", orden.ordenId(), tickets.size());
            }

            return null;
        }
        catch (Exception e)
        {
            // Relanzar: Lambda reintenta el lote y SQS lo manda a la DLQ tras maxReceiveCount.
            LOG.errorf(e, "Fallo procesando lote SQS");
            throw new RuntimeException(e);
        }
    }
}
