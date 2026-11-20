import { z } from 'zod';
import ApiError from '../utils/ApiError.js';

export const validate =
  (schema) =>
  (req, res, next) => {
    try {
      req.validated = schema.parse({
        body: req.body,
        query: req.query,
        params: req.params,
      });
      next();
    } catch (err) {
      if (err instanceof z.ZodError) {
        const details = err.issues.map((issue) => ({
          field: issue.path.join('.'),
          message: issue.message,
        }));
        return next(
          new ApiError(400, 'Validation failed', 'VALIDATION_ERROR', details)
        );
      }
      return next(err);
    }
  };

export default validate;
