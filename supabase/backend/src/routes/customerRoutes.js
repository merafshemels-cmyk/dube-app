import { Router } from 'express';
import { authenticate } from '../middlewares/authenticate.js';
import { validate } from '../middlewares/validate.js';
import {
  createCustomerSchema,
  updateCustomerSchema,
  customerIdParamSchema,
} from '../schemas/customerSchema.js';
import {
  listCustomers,
  getCustomer,
  createCustomer,
  updateCustomer,
  deleteCustomer,
} from '../controllers/customerController.js';

const router = Router();

router.use(authenticate);

router.get('/', listCustomers);
router.post('/', validate(createCustomerSchema), createCustomer);
router.get('/:id', validate(customerIdParamSchema), getCustomer);
router.patch('/:id', validate(updateCustomerSchema), updateCustomer);
router.delete('/:id', validate(customerIdParamSchema), deleteCustomer);

export default router;
